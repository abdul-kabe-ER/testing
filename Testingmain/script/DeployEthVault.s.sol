// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {EthVault} from "../src/EthVault.sol";

contract DeployEthVault is Script {
    function run() external returns (EthVault vault) {
        vm.startBroadcast();
        vault = new EthVault();
        vm.stopBroadcast();
    }
}
