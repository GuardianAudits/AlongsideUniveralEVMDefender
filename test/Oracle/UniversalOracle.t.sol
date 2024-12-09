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
        feeds[0] = UniversalOracle.Feed({feedType: UniversalOracle.FeedType.Manual, oracleData: bytes31(uint248(150 ether))});

        oracle.setFeeds(assets, feeds);
    }

    function test_local_manualPrice() public view {
        uint256 uSolPrice = oracle.getLatestPrice(uSol);

        assertEq(uSolPrice, 150 ether);
    }
}

contract UniversalOracleForkTests is UniversalOracleTests {
    address public constant SEQUENCER_UPTIME_FEED_ARB = 0xFdB631F5EE196F0ed6FAa767959853A9F217697D;
    address public constant SEQUENCER_UPTIME_FEED_BASE = 0xBCF85224fc0756B9Fa45aA7892530B47e10b6433;

    address public constant SOL_PRICE_FEED_ARB = 0x24ceA4b8ce57cdA5058b924B9B9987992450590c;

    function setUp() public override {
        vm.createSelectFork(vm.rpcUrl("arbitrum"));
        oracle = new UniversalOracle(address(this));
        oracle.initialize(SEQUENCER_UPTIME_FEED_ARB, new address[](0), new UniversalOracle.Feed[](0));

        address[] memory assets = new address[](1);
        UniversalOracle.Feed[] memory feeds = new UniversalOracle.Feed[](1);
        assets[0] = uSol;
        feeds[0] = UniversalOracle.Feed({
            feedType: UniversalOracle.FeedType.Chainlink,
            oracleData: bytes31(bytes20(address(SOL_PRICE_FEED_ARB)))
        });

        oracle.setFeeds(assets, feeds);
    }

    function test_fork_chainlinkPrice() public view {
        uint256 uSolPrice = oracle.getLatestPrice(uSol);

        assertGt(uSolPrice, 100 ether);

        console.log("uSol price:", uSolPrice);
    }
}
