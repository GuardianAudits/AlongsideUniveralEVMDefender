// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

enum Environment {
    Development,
    Staging,
    Production
}

enum UniversalChain {
    Arbitrum,
    Base,
    Avalanche,
    Polygon
}

struct UniversalContracts {
    address factory;
    address beacon;
    address reactor;
    address quoter;
}

struct ExternalContracts {
    address usdc;
    address socket;
    address sequencerUpTimeFeed;
}

enum FeedType {
    Manual,
    Chainlink
}

struct Asset {
    string name;
    string symbol;
    address assetAddr;
    FeedType feedType;
    bytes31 feed;
}

struct Actor {
    string name;
    address account;
    bytes32[] roles;
    uint256 limit;
}

library TypesLibrary {
    function toString(Environment self) internal pure returns (string memory) {
        if (self == Environment.Development) return "development";
        if (self == Environment.Staging) return "staging";
        if (self == Environment.Production) return "production";

        revert("Invalid environment");
    }

    function toString(UniversalChain self) internal pure returns (bytes memory) {
        if (self == UniversalChain.Arbitrum) return "arbitrum";
        if (self == UniversalChain.Base) return "base";
        if (self == UniversalChain.Avalanche) return "avalanche";
        if (self == UniversalChain.Polygon) return "polygon";

        revert("Invalid chain");
    }
}
