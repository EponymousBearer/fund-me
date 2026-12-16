// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AggregatorV3Interface} from "./interfaces/AggregatorV3Interface.sol";

/// @title PriceConverter
/// @notice ETH ki miqdaar ko USD mein badalne wali library.
/// Library = reusable functions ka group. Is ki apni storage nahi hoti aur yeh ETH nahi rakh sakti.
/// `using PriceConverter for uint256;` likhne ke baad `msg.value.getConversionRate(feed)` likh sakte hain.
library PriceConverter {
    /// @notice Chainlink se 1 ETH ki USD price lao, 18 decimals mein.
    function getPrice(AggregatorV3Interface priceFeed) internal view returns (uint256) {
        // Hamein sirf "answer" chahiye, baqi values ki jagah khaali comma chhor di
        // forge-lint: disable-next-line(unused-return)
        (, int256 answer,,,) = priceFeed.latestRoundData();
        // Chainlink price 8 decimals mein deta hai (2000 USD = 2000_00000000)
        // ETH (wei) 18 decimals mein hai, is liye 10 aur decimals (1e10) laga kar barabar karte hain
        // int256 → uint256: ETH ki price kabhi negative nahi hoti, is liye cast mehfooz hai
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint256(answer) * 1e10;
    }

    /// @notice Kitne wei ki USD value kya hai (18 decimals mein).
    function getConversionRate(uint256 ethAmount, AggregatorV3Interface priceFeed) internal view returns (uint256) {
        uint256 ethPrice = getPrice(priceFeed); // misaal: 2000e18
        // Dono 18 decimals mein hain, multiply se 36 ho jate, is liye 1e18 se divide
        // Pehle multiply phir divide: Solidity mein decimal nahi hota, ulta karte to value kat jati
        uint256 ethAmountInUsd = (ethPrice * ethAmount) / 1e18;
        return ethAmountInUsd;
    }
}
