// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.20;

// import {Test, console} from "forge-std/Test.sol";

// import {MerchantOracle} from "src/Oracle/MerchantOracle.sol";

// abstract contract MerchantOracleTests is Test {
//     MerchantOracle public oracle;
//     address public immutable uSol = makeAddr("uSol");

//     function setUp() public virtual;
// }

// contract MerchantOracleLocalTests is MerchantOracleTests {
//     function setUp() public override {
//         oracle = new MerchantOracle(address(this));
//         oracle.initialize(makeAddr("SEQUENCER UPTIME FEED"), new address[](0), new MerchantOracle.Feed[](0));

//         address[] memory assets = new address[](1);
//         MerchantOracle.Feed[] memory feeds = new MerchantOracle.Feed[](1);
//         assets[0] = uSol;
//         feeds[0] =
//             MerchantOracle.Feed({feedType: MerchantOracle.FeedType.Manual, oracleData: bytes31(uint248(150 ether))});

//         oracle.setFeeds(assets, feeds);
//     }

//     function test_local_manualPrice() public view {
//         uint256 uSolPrice = oracle.getLatestPrice(uSol);

//         assertEq(uSolPrice, 150 ether);
//     }
// }
