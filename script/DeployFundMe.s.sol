// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {FundMe} from "../src/FundMe.sol";
import {HelperConfig} from "./HelperConfig.s.sol";

/// @title DeployFundMe
/// @notice FundMe deploy karta hai. Price feed ka address HelperConfig se leta hai,
/// is liye yahi script Sepolia aur local dono pe chal jata hai.
contract DeployFundMe is Script {
    function run() external returns (FundMe, HelperConfig) {
        // Broadcast se PEHLE config banao (mock deploy bhi isi mein hota hai)
        HelperConfig helperConfig = new HelperConfig();
        address ethUsdPriceFeed = helperConfig.activeNetworkConfig();

        vm.startBroadcast(); // is ke baad wali calls asli transactions banengi
        FundMe fundMe = new FundMe(ethUsdPriceFeed);
        vm.stopBroadcast();

        console.log("FundMe deployed at:", address(fundMe));
        return (fundMe, helperConfig);
    }
}
