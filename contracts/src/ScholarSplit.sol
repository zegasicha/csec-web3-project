// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

contract ScholarSplit {
    // --- Constants & Immutables ---
    // Solidity has no decimal numbers, so 100% = 10,000 basis points (bps).
    // Example: 70% = 7000, 20% = 2000, 10% = 1000.
    uint256 public constant BPS_DENOMINATOR = 10_000;
    address public immutable platform;

    // --- Data Structures ---
    struct Course {
        address instructor;
        uint256 price;
        uint256 instructorBps;
        uint256 platformBps;
        uint256 scholarshipBps;
        uint256 scholarshipPool;
        uint256 totalSponsored;
        uint256 paidEnrollments;
        uint256 scholarshipsAwarded;
        bool exists;
    }

    struct DrawCommit {
        bytes32 seedHash;
        uint256 commitTimestamp;
        bool active;
    }

    // --- Storage (On-Chain State) ---
    uint256 public courseCount;
    mapping(uint256 => Course) public courses;
    mapping(uint256 => DrawCommit) public drawCommits;
    mapping(uint256 => mapping(address => bool)) public hasAccess;
    mapping(uint256 => mapping(address => bool)) public hasApplied;
    mapping(uint256 => address[]) private applicants;
    mapping(address => uint256) public pendingWithdrawals;

    // --- Custom Errors ---
    error NotPlatform();
    error ZeroAddress();
    error ZeroAmount();
    error CourseNotFound();
    error InvalidPrice();
    error InvalidSplits();
    error AlreadyEnrolled();
    error IncorrectPayment();
    error AlreadyApplied();
    error PoolNotReady();
    error NoApplicants();
    error DrawAlreadyCommitted();
    error NoActiveCommit();
    error RevealTooSoon();
    error InvalidSeed();
    error NothingToWithdraw();
    error TransferFailed();

    // --- Events (Public Logs for Frontend & BaseScan) ---
    event CourseCreated(
        uint256 indexed courseId,
        address indexed instructor,
        uint256 price,
        uint256 instructorBps,
        uint256 platformBps,
        uint256 scholarshipBps
    );
    event Enrolled(
        uint256 indexed courseId,
        address indexed student,
        uint256 price,
        uint256 instructorShare,
        uint256 platformShare,
        uint256 scholarshipShare
    );
    event ScholarshipSponsored(
        uint256 indexed courseId,
        address indexed sponsor,
        uint256 amount,
        uint256 newPoolBalance
    );
    event ScholarshipApplied(uint256 indexed courseId, address indexed applicant);
    event DrawCommitted(
        uint256 indexed courseId,
        bytes32 seedHash,
        uint256 commitTimestamp
    );
    event ScholarshipAwarded(
        uint256 indexed courseId,
        address indexed winner,
        uint256 instructorPayout,
        uint256 remainingPool
    );
    event Withdrawn(address indexed account, uint256 amount);

    // Runs once when deployed: locks your deployer wallet as the platform address
    constructor() {
        platform = msg.sender;
    }
        // --- Core Functions: Course Setup, Enrollment & Sponsorship ---

    function createCourse(
        address instructor,
        uint256 price,
        uint256 instructorBps,
        uint256 platformBps,
        uint256 scholarshipBps
    ) external returns (uint256 courseId) {
        if (msg.sender != platform) revert NotPlatform();
        if (instructor == address(0)) revert ZeroAddress();
        if (price == 0) revert InvalidPrice();
        if (instructorBps + platformBps + scholarshipBps != BPS_DENOMINATOR) {
            revert InvalidSplits();
        }

        // First course gets ID 1 (leaves 0 unused for cleaner debugging).
        courseId = ++courseCount;

        courses[courseId] = Course({
            instructor: instructor,
            price: price,
            instructorBps: instructorBps,
            platformBps: platformBps,
            scholarshipBps: scholarshipBps,
            scholarshipPool: 0,
            totalSponsored: 0,
            paidEnrollments: 0,
            scholarshipsAwarded: 0,
            exists: true
        });

        emit CourseCreated(
            courseId,
            instructor,
            price,
            instructorBps,
            platformBps,
            scholarshipBps
        );
    }

    function enroll(uint256 courseId) external payable {
        Course storage course = courses[courseId];
        if (!course.exists) revert CourseNotFound();
        if (hasAccess[courseId][msg.sender]) revert AlreadyEnrolled();
        if (msg.value != course.price) revert IncorrectPayment();

        // Multiply BEFORE dividing (prevents integer division rounding to 0).
        // Assigning the remainder to the scholarship pool guarantees zero stuck wei.
        uint256 instructorShare = (msg.value * course.instructorBps) / BPS_DENOMINATOR;
        uint256 platformShare = (msg.value * course.platformBps) / BPS_DENOMINATOR;
        uint256 scholarshipShare = msg.value - instructorShare - platformShare;

        hasAccess[courseId][msg.sender] = true;
        course.paidEnrollments += 1;
        course.scholarshipPool += scholarshipShare;
        pendingWithdrawals[course.instructor] += instructorShare;
        pendingWithdrawals[platform] += platformShare;

        emit Enrolled(
            courseId,
            msg.sender,
            msg.value,
            instructorShare,
            platformShare,
            scholarshipShare
        );
    }

    function sponsorScholarship(uint256 courseId) external payable {
        Course storage course = courses[courseId];
        if (!course.exists) revert CourseNotFound();
        if (msg.value == 0) revert ZeroAmount();

        course.scholarshipPool += msg.value;
        course.totalSponsored += msg.value;

        emit ScholarshipSponsored(
            courseId,
            msg.sender,
            msg.value,
            course.scholarshipPool
        );
    }
    // --- Scholarship Applications & Commit-Reveal Draw ---

    function applyForScholarship(uint256 courseId) external {
        Course storage course = courses[courseId];
        if (!course.exists) revert CourseNotFound();
        if (hasAccess[courseId][msg.sender]) revert AlreadyEnrolled();
        if (hasApplied[courseId][msg.sender]) revert AlreadyApplied();

        hasApplied[courseId][msg.sender] = true;
        applicants[courseId].push(msg.sender);

        emit ScholarshipApplied(courseId, msg.sender);
    }

    function commitDrawSeed(uint256 courseId, bytes32 seedHash) external {
        if (msg.sender != platform) revert NotPlatform();
        Course storage course = courses[courseId];
        if (!course.exists) revert CourseNotFound();
        if (course.scholarshipPool < course.price) revert PoolNotReady();
        if (applicants[courseId].length == 0) revert NoApplicants();
        if (drawCommits[courseId].active) revert DrawAlreadyCommitted();

        drawCommits[courseId] = DrawCommit({
            seedHash: seedHash,
            commitTimestamp: block.timestamp,
            active: true
        });

        emit DrawCommitted(courseId, seedHash, block.timestamp);
    }

    function revealAndDraw(
        uint256 courseId,
        string calldata secret,
        bytes32 salt
    ) external {
        if (msg.sender != platform) revert NotPlatform();
        Course storage course = courses[courseId];
        if (!course.exists) revert CourseNotFound();

        DrawCommit storage commit = drawCommits[courseId];
        if (!commit.active) revert NoActiveCommit();
        // Wait at least 2 seconds so the reveal executes in a later block than the commit.
        if (block.timestamp < commit.commitTimestamp + 2) revert RevealTooSoon();
        if (keccak256(abi.encode(secret, salt)) != commit.seedHash) revert InvalidSeed();
        if (course.scholarshipPool < course.price) revert PoolNotReady();

        address[] storage list = applicants[courseId];
        address winner;

               while (list.length > 0) {
            uint256 winnerIndex = uint256(
                keccak256(abi.encode(secret, block.prevrandao, courseId, list.length))
            ) % list.length;
            address candidate = list[winnerIndex];

            // Swap-and-pop removes the selected entry in O(1) without leaving empty gaps.
            uint256 lastIndex = list.length - 1;
            if (winnerIndex != lastIndex) {
                list[winnerIndex] = list[lastIndex];
            }
            list.pop();
            hasApplied[courseId][candidate] = false;

            // Skip anyone who applied for free earlier and later paid to enroll.
            if (!hasAccess[courseId][candidate]) {
                winner = candidate;
                break;
            }
        }

        if (winner == address(0)) revert NoApplicants();

        // Clear the active commit so this draw cannot be re-run without a new round.
        delete drawCommits[courseId];

        // 100% of a scholarship seat pays the instructor (0% platform cut on scholarship seats).
        uint256 instructorPayout = course.price;
        course.scholarshipPool -= course.price;
        course.scholarshipsAwarded += 1;
        hasAccess[courseId][winner] = true;
        pendingWithdrawals[course.instructor] += instructorPayout;

        emit ScholarshipAwarded(
            courseId,
            winner,
            instructorPayout,
            course.scholarshipPool
        );
    }

    // --- Safe Pull Withdrawal ---

       function withdraw() external {
        uint256 amount = pendingWithdrawals[msg.sender];
        if (amount == 0) revert NothingToWithdraw();

        pendingWithdrawals[msg.sender] = 0;
        emit Withdrawn(msg.sender, amount);

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        if (!success) revert TransferFailed();
    }


    // --- Read-Only Views (Free, No Wallet Needed) ---

    function getCourse(uint256 courseId) external view returns (Course memory) {
        if (!courses[courseId].exists) revert CourseNotFound();
        return courses[courseId];
    }

    function getApplicants(uint256 courseId) external view returns (address[] memory) {
        return applicants[courseId];
    }

    function getApplicantCount(uint256 courseId) external view returns (uint256) {
        return applicants[courseId].length;
    }

    function checkAccess(uint256 courseId, address user) external view returns (bool) {
        return hasAccess[courseId][user];
    }


}
