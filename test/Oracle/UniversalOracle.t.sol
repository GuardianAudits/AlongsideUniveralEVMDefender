// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";

import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";

abstract contract UniversalOracleTests is Test {
    UniversalOracle public oracle;
    address public immutable uSol = makeAddr("uSol");

    function setUp() public virtual;
}

contract UniversalOracleLocalTests is UniversalOracleTests {
    function setUp() public override {
        oracle = new UniversalOracle(address(this));
        oracle.initialize(makeAddr("SEQUENCER UPTIME FEED"), new address[](0), new UniversalOracle.Feed[](0));

        address[] memory assets = new address[](1);
        UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](1);
        assets[0] = uSol;
        feeds[0] =
            UniversalOracle.Feed({feedType: UniversalOracle.FeedType.Manual, oracleData: bytes31(uint248(150 ether))});

        oracle.setFeeds(assets, feeds);
    }

    function test_local_manualPrice() public view {
        uint256 uSolPrice = oracle.getLatestPrice(uSol);

        assertEq(uSolPrice, 150 ether);
    }
}
