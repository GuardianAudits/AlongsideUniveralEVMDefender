// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

enum Environment {
    Development,
    Staging,
    Production
}

enum UniversalChain {
    Ethereum,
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
    address oracle;
    address merchantController;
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

    function toString(UniversalChain self) internal pure returns (string memory) {
        if (self == UniversalChain.Ethereum) return "ethereum";
        if (self == UniversalChain.Arbitrum) return "arbitrum";
        if (self == UniversalChain.Base) return "base";
        if (self == UniversalChain.Avalanche) return "avalanche";
        if (self == UniversalChain.Polygon) return "polygon";

        revert("Invalid chain");
    }

    function chainId(UniversalChain self) internal pure returns (uint256) {
        if (self == UniversalChain.Ethereum) return 1;
        if (self == UniversalChain.Arbitrum) return 42161;
        if (self == UniversalChain.Base) return 8453;

        revert("Invalid chain");
    }

    function chainIdToChain(uint256 _chainId) internal pure returns (UniversalChain) {
        if (_chainId == 1) return UniversalChain.Ethereum;
        if (_chainId == 42161) return UniversalChain.Arbitrum;
        if (_chainId == 8453) return UniversalChain.Base;

        revert("Invalid chain");
    }

    function remainingChains(UniversalChain self, UniversalChain[] memory chains) internal pure returns (UniversalChain[] memory supportedChains) {
        supportedChains = new UniversalChain[](chains.length - 1);
        uint256 index;
        for (uint256 i; i < chains.length; ++i) {
            if (chains[i] != self) {
                supportedChains[index] = chains[i];
                ++index;
            }
        }
    }

    function remainingChainsIds(UniversalChain self, UniversalChain[] memory chains) internal pure returns (uint256[] memory supportedChains) {
        supportedChains = new uint256[](chains.length - 1);
        uint256 index;
        for (uint256 i; i < chains.length; ++i) {
            if (chains[i] != self) {
                supportedChains[index] = chainId(chains[i]);
                ++index;
            }
        }
    }
}
