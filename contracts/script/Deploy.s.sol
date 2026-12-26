// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import {Script, console2} from "forge-std/Script.sol";
import {ScholarSplit} from "../src/ScholarSplit.sol";

contract DeployScholarSplit is Script {
    function run() external returns (ScholarSplit deployed) {
        vm.startBroadcast();
        deployed = new ScholarSplit();
        vm.stopBroadcast();

        console2.log("ScholarSplit deployed at:", address(deployed));
        console2.log("Platform admin:", deployed.platform());
    }
}
