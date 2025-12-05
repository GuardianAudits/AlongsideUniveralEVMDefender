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
    Polygon,
    World,
    Katana,
    Unichain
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

struct Merchant {
    string name;
    address merchantAddr;
    uint256 limit;
}

bytes32 constant DEFAULT_ADMIN_ROLE = bytes32(0);
bytes32 constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
bytes32 constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
bytes32 constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
bytes32 constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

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
        if (self == UniversalChain.World) return "world";
        if (self == UniversalChain.Katana) return "katana";

        revert("Invalid chain");
    }

    function toEnvironment(string memory environment) internal pure returns (Environment) {
        if (keccak256(abi.encodePacked(environment)) == keccak256(abi.encodePacked("production"))) {
            return Environment.Production;
        }
        if (keccak256(abi.encodePacked(environment)) == keccak256(abi.encodePacked("staging"))) {
            return Environment.Staging;
        }
        if (keccak256(abi.encodePacked(environment)) == keccak256(abi.encodePacked("development"))) {
            return Environment.Development;
        }

        revert("Invalid environment");
    }

    function chainId(UniversalChain self, Environment environment) internal pure returns (uint256) {
        if (environment == Environment.Production) {
            if (self == UniversalChain.Ethereum) return 1;
            if (self == UniversalChain.Arbitrum) return 42161;
            if (self == UniversalChain.Base) return 8453;
            if (self == UniversalChain.Avalanche) return 43114;
            if (self == UniversalChain.Polygon) return 137;
            if (self == UniversalChain.World) return 480;
            if (self == UniversalChain.Katana) revert("Unsupported Environment");
        }
        if (environment == Environment.Staging) {
            if (self == UniversalChain.Ethereum) return 11155111;
            if (self == UniversalChain.Arbitrum) return 421614;
            if (self == UniversalChain.Base) return 84532;
            if (self == UniversalChain.Avalanche) return 43113;
            if (self == UniversalChain.Polygon) return 80002;
            if (self == UniversalChain.World) return 4801;
            if (self == UniversalChain.Katana) return 129399;
        }
        if (environment == Environment.Development) {
            if (self == UniversalChain.Arbitrum) return 4216142;
            if (self == UniversalChain.Base) return 845321;
            if (self == UniversalChain.Avalanche) return 431133;
            if (self == UniversalChain.Polygon) return 800011;
            if (self == UniversalChain.World) return 48011;
            if (self == UniversalChain.Katana) revert("Unsupported Environment");
        }

        revert("Invalid chain");
    }

    function chainIdToChain(uint256 _chainId, Environment environment) internal pure returns (UniversalChain) {
        if (environment == Environment.Production) {
            if (_chainId == 1) return UniversalChain.Ethereum;
            if (_chainId == 42161) return UniversalChain.Arbitrum;
            if (_chainId == 8453) return UniversalChain.Base;
            if (_chainId == 43114) return UniversalChain.Avalanche;
            if (_chainId == 137) return UniversalChain.Polygon;
            if (_chainId == 480) return UniversalChain.World;
        }
        if (environment == Environment.Staging) {
            if (_chainId == 11155111) return UniversalChain.Ethereum;
            if (_chainId == 421614) return UniversalChain.Arbitrum;
            if (_chainId == 84532) return UniversalChain.Base;
            if (_chainId == 43113) return UniversalChain.Avalanche;
            if (_chainId == 80002) return UniversalChain.Polygon;
            if (_chainId == 4801) return UniversalChain.World;
            if (_chainId == 129399) return UniversalChain.Katana;
        }
        if (environment == Environment.Development) {
            if (_chainId == 4216142) return UniversalChain.Arbitrum;
            if (_chainId == 845321) return UniversalChain.Base;
            if (_chainId == 431133) return UniversalChain.Avalanche;
            if (_chainId == 800011) return UniversalChain.Polygon;
            if (_chainId == 48011) return UniversalChain.World;
        }

        revert("Invalid chain");
    }

    function roleToString(bytes32 role) internal pure returns (string memory) {
        if (role == keccak256("DEFAULT_ADMIN_ROLE")) return "DEFAULT ADMIN_ROLE";
        if (role == keccak256("RESPONDER_ROLE")) return "RESPONDER_ROLE";
        if (role == keccak256("WITNESS_ROLE")) return "WITNESS_ROLE";
        if (role == keccak256("EXECUTOR_ROLE")) return "EXECUTOR_ROLE";
        if (role == keccak256("MERCHANT_ROLE")) return "MERCHANT_ROLE";
        else return "UNKNOWN ROLE!";
    }

    function remainingChains(UniversalChain self, UniversalChain[] memory chains)
        internal
        pure
        returns (UniversalChain[] memory supportedChains)
    {
        supportedChains = new UniversalChain[](chains.length - 1);
        uint256 index;
        for (uint256 i; i < chains.length; ++i) {
            if (chains[i] != self) {
                supportedChains[index] = chains[i];
                ++index;
            }
        }
    }

    function remainingChainsIds(UniversalChain self, Environment environment, UniversalChain[] memory chains)
        internal
        pure
        returns (uint256[] memory supportedChains)
    {
        supportedChains = new uint256[](chains.length - 1);
        uint256 index;
        for (uint256 i; i < chains.length; ++i) {
            if (chains[i] != self) {
                supportedChains[index] = chainId(chains[i], environment);
                ++index;
            }
        }
    }

    function actorsToAccountsAndRoles(Actor[] memory actors)
        internal
        pure
        returns (address[] memory accounts, bytes32[] memory roles)
    {
        uint256 length;
        for (uint256 i; i < actors.length; ++i) {
            for (uint256 j; j < actors[i].roles.length; ++j) {
                length++;
            }
        }

        accounts = new address[](length);
        roles = new bytes32[](length);
        uint256 index;
        for (uint256 i; i < actors.length; ++i) {
            for (uint256 j; j < actors[i].roles.length; ++j) {
                accounts[index] = actors[i].account;
                roles[index] = actors[i].roles[j];
                index++;
            }
        }

        return (accounts, roles);
    }
}
