// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {Test} from "forge-std/Test.sol";
import {ScholarSplit} from "../src/ScholarSplit.sol";

contract ScholarSplitTest is Test {
    ScholarSplit public scholarSplit;

    address public platform = makeAddr("platform");
    address public instructor = makeAddr("instructor");
    address public student1 = makeAddr("student1");
    address public sponsor = makeAddr("sponsor");
    address public applicant1 = makeAddr("applicant1");
    address public applicant2 = makeAddr("applicant2");
    address public attacker = makeAddr("attacker");

    uint256 public constant PRICE = 0.01 ether;

    function setUp() public {
        vm.prank(platform);
        scholarSplit = new ScholarSplit();

        vm.deal(student1, 1 ether);
        vm.deal(applicant1, 1 ether);
        vm.deal(sponsor, 1 ether);
    }

    function _createDefaultCourse() internal returns (uint256) {
        vm.prank(platform);
        return scholarSplit.createCourse(instructor, PRICE, 7000, 2000, 1000);
    }

    function testCreateCourseAndRejectInvalidSplits() public {
        vm.prank(attacker);
        vm.expectRevert(ScholarSplit.NotPlatform.selector);
        scholarSplit.createCourse(instructor, PRICE, 7000, 2000, 1000);

        vm.prank(platform);
        vm.expectRevert(ScholarSplit.InvalidSplits.selector);
        scholarSplit.createCourse(instructor, PRICE, 7000, 2000, 500);

        uint256 courseId = _createDefaultCourse();
        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);

        assertEq(courseId, 1);
        assertEq(course.instructor, instructor);
        assertEq(course.price, PRICE);
        assertEq(course.scholarshipBps, 1000);
    }

    function testEnrollSplitsExactFeeAndGrantsAccess() public {
        uint256 courseId = _createDefaultCourse();

        vm.prank(student1);
        vm.expectRevert(ScholarSplit.IncorrectPayment.selector);
        scholarSplit.enroll{value: 0.005 ether}(courseId);

        vm.prank(student1);
        scholarSplit.enroll{value: PRICE}(courseId);

        assertTrue(scholarSplit.checkAccess(courseId, student1));
        assertEq(scholarSplit.pendingWithdrawals(instructor), 0.007 ether);
        assertEq(scholarSplit.pendingWithdrawals(platform), 0.002 ether);

        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);
        assertEq(course.scholarshipPool, 0.001 ether);
        assertEq(course.paidEnrollments, 1);

        vm.prank(student1);
        vm.expectRevert(ScholarSplit.AlreadyEnrolled.selector);
        scholarSplit.enroll{value: PRICE}(courseId);
    }

    function testEnrollHandlesRoundingWithoutStuckWei() public {
        vm.prank(platform);
        uint256 courseId = scholarSplit.createCourse(instructor, 1001, 7000, 2000, 1000);

        vm.prank(student1);
        scholarSplit.enroll{value: 1001}(courseId);

        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);
        assertEq(scholarSplit.pendingWithdrawals(instructor), 700);
        assertEq(scholarSplit.pendingWithdrawals(platform), 200);
        assertEq(course.scholarshipPool, 101);
               assertEq(
            scholarSplit.pendingWithdrawals(instructor) +
                scholarSplit.pendingWithdrawals(platform) +
                course.scholarshipPool,
            1001
        );

    }

    function testSponsorScholarshipTopsUpPool() public {
        uint256 courseId = _createDefaultCourse();

        vm.prank(sponsor);
        scholarSplit.sponsorScholarship{value: PRICE}(courseId);

        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);
        assertEq(course.scholarshipPool, PRICE);
        assertEq(course.totalSponsored, PRICE);
        assertFalse(scholarSplit.checkAccess(courseId, sponsor));
    }

    function testCommitRevealDrawAwardsWinnerAndPaysInstructor() public {
        uint256 courseId = _createDefaultCourse();

        vm.prank(sponsor);
        scholarSplit.sponsorScholarship{value: PRICE}(courseId);

        vm.prank(applicant1);
        scholarSplit.applyForScholarship(courseId);
        vm.prank(applicant2);
        scholarSplit.applyForScholarship(courseId);

        string memory secret = "astu-fair-draw";
        bytes32 salt = bytes32("salt1");
        bytes32 seedHash = keccak256(abi.encode(secret, salt));

        vm.prank(platform);
        scholarSplit.commitDrawSeed(courseId, seedHash);

        // Too soon (same timestamp as commit)
        vm.prank(platform);
        vm.expectRevert(ScholarSplit.RevealTooSoon.selector);
        scholarSplit.revealAndDraw(courseId, secret, salt);

        // Jump forward 2 seconds on the local test clock
        vm.warp(block.timestamp + 2);

        // Wrong seed rejected
        vm.prank(platform);
        vm.expectRevert(ScholarSplit.InvalidSeed.selector);
        scholarSplit.revealAndDraw(courseId, "wrong-secret", salt);

        // Real reveal succeeds
        vm.prank(platform);
        scholarSplit.revealAndDraw(courseId, secret, salt);

        bool app1Won = scholarSplit.checkAccess(courseId, applicant1);
        bool app2Won = scholarSplit.checkAccess(courseId, applicant2);
        assertTrue(app1Won != app2Won);

        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);
        assertEq(course.scholarshipPool, 0);
        assertEq(course.scholarshipsAwarded, 1);
        assertEq(scholarSplit.getApplicantCount(courseId), 1);
        assertEq(scholarSplit.pendingWithdrawals(instructor), PRICE);
        assertEq(scholarSplit.pendingWithdrawals(platform), 0);

        // Cannot re-roll the same draw commit
        vm.prank(platform);
        vm.expectRevert(ScholarSplit.NoActiveCommit.selector);
        scholarSplit.revealAndDraw(courseId, secret, salt);
    }

    function testDrawSkipsApplicantWhoLaterPaid() public {
        uint256 courseId = _createDefaultCourse();

        vm.prank(applicant1);
        scholarSplit.applyForScholarship(courseId);

        // applicant1 pays later (adds 0.001 ETH to scholarship pool)
        vm.prank(applicant1);
        scholarSplit.enroll{value: PRICE}(courseId);

        vm.prank(applicant2);
        scholarSplit.applyForScholarship(courseId);

        // Sponsor tops up the remaining 0.009 ETH
        vm.prank(sponsor);
        scholarSplit.sponsorScholarship{value: 0.009 ether}(courseId);

        string memory secret = "skip-paid-test";
        bytes32 salt = bytes32("salt2");

        vm.prank(platform);
        scholarSplit.commitDrawSeed(courseId, keccak256(abi.encode(secret, salt)));

        vm.warp(block.timestamp + 2);

        vm.prank(platform);
        scholarSplit.revealAndDraw(courseId, secret, salt);

        assertTrue(scholarSplit.checkAccess(courseId, applicant1));
        assertTrue(scholarSplit.checkAccess(courseId, applicant2));

        ScholarSplit.Course memory course = scholarSplit.getCourse(courseId);
        assertEq(course.scholarshipPool, 0);
        assertEq(course.scholarshipsAwarded, 1);
        assertEq(scholarSplit.pendingWithdrawals(instructor), 0.017 ether);
    }

    function testWithdrawTransfersEthAndRevertsWhenEmpty() public {
        uint256 courseId = _createDefaultCourse();

        vm.prank(student1);
        scholarSplit.enroll{value: PRICE}(courseId);

        uint256 balanceBefore = instructor.balance;

        vm.prank(instructor);
        scholarSplit.withdraw();

        assertEq(instructor.balance - balanceBefore, 0.007 ether);
        assertEq(scholarSplit.pendingWithdrawals(instructor), 0);

        vm.prank(instructor);
        vm.expectRevert(ScholarSplit.NothingToWithdraw.selector);
        scholarSplit.withdraw();
    }

    function testCannotReenterWithdraw() public {
        ReentrantAttacker evilInstructor = new ReentrantAttacker(scholarSplit);

        vm.prank(platform);
        uint256 courseId = scholarSplit.createCourse(
            address(evilInstructor),
            PRICE,
            7000,
            2000,
            1000
        );

        vm.prank(student1);
        scholarSplit.enroll{value: PRICE}(courseId);

        vm.prank(sponsor);
        scholarSplit.sponsorScholarship{value: PRICE}(courseId);

        evilInstructor.attack();

        assertFalse(evilInstructor.reenterSucceeded());
        assertEq(address(evilInstructor).balance, 0.007 ether);
        assertEq(address(scholarSplit).balance, 0.013 ether);
        assertEq(scholarSplit.pendingWithdrawals(address(evilInstructor)), 0);
    }
}

contract ReentrantAttacker {
    ScholarSplit public target;
    bool public reenterSucceeded;

    constructor(ScholarSplit _target) {
        target = _target;
    }

    function attack() external {
        target.withdraw();
    }

    receive() external payable {
        if (address(target).balance >= 0.007 ether) {
            try target.withdraw() {
                reenterSucceeded = true;
            } catch {
                // Expected: balance was already zeroed before the ETH transfer.
            }
        }
    }
}
