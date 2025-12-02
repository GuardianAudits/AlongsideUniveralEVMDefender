// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "lib/uniswap-hooks/lib/v4-periphery/src/utils/HookMiner.sol";
import {UniversalJitHook} from "../src/v4-hook/UniversalJitHook.sol";
import {IMinimalJITOracle} from "../src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {IMinimalMerchantController} from "../src/v4-hook/interfaces/IMinimalMerchantController.sol";
import {IERC20} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";

/// @notice Deploys the UniversalJitHook contract using CREATE2 with a pre-mined salt
contract DeployHook is Script {
    address constant CREATE2_DEPLOYER = address(0x4e59b44847b379578588920cA78FbF26c0B4956C);
    address constant UNICHAIN_POOL_MANAGER = address(0x1F98400000000000000000000000000000000004);
    address constant TEST_WALLET = address(0xDD2BFf2A942dF7E687D7A16B027A2b4bE13A5dFa);

    function run() public {
        // Define the expected flags (must match MineHook.s.sol)
        uint160 expectedFlags = uint160(
            Hooks.BEFORE_INITIALIZE_FLAG |
                Hooks.BEFORE_ADD_LIQUIDITY_FLAG |
                Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG |
                Hooks.BEFORE_SWAP_FLAG |
                Hooks.BEFORE_DONATE_FLAG |
                Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG
        );

        // Get constructor arguments (must match MineHook.s.sol)
        address poolManager = UNICHAIN_POOL_MANAGER;
        address oracle = address(0x52F3780851f9E1E3f2af2610B3E8fd713e9c5466);
        address merchantController = vm.envOr(
            "MERCHANT_CONTROLLER",
            address(0x1)
        );
        address pairToken = address(0x4298005F8613A036AB635C26Cc01A2A06220E322);
        address merchant = TEST_WALLET;

        // Get salt from environment variable (required)
        bytes32 salt = bytes32(0x0000000000000000000000000000000000000000000000000000000000001c9b);
        require(salt != bytes32(0), "DeployHook: SALT environment variable must be set");

        // Encode constructor arguments (must match MineHook.s.sol exactly)
        bytes memory constructorArgs = abi.encode(
            IPoolManager(poolManager),
            IMinimalJITOracle(oracle),
            IMinimalMerchantController(merchantController),
            IERC20(pairToken),
            TEST_WALLET,
            TEST_WALLET
        );

        // Compute expected address using HookMiner
        bytes memory creationCodeWithArgs = abi.encodePacked(
            type(UniversalJitHook).creationCode,
            constructorArgs
        );
        address expectedAddress = HookMiner.computeAddress(
            CREATE2_DEPLOYER,
            uint256(salt),
            creationCodeWithArgs
        );

        console.log("Expected hook address:", expectedAddress);
        console.log("Salt:", vm.toString(salt));
        console.log("PoolManager:", poolManager);
        console.log("Oracle:", oracle);
        console.log("MerchantController:", merchantController);
        console.log("PairToken:", pairToken);
        console.log("Owner:", TEST_WALLET);
        console.log("Merchant:", merchant);

        // Validate expected flags
        uint160 actualFlags = uint160(expectedAddress) & Hooks.ALL_HOOK_MASK;
        require(
            actualFlags == expectedFlags,
            "DeployHook: expected flags do not match computed address flags"
        );
        console.log("Flags validation passed");

        // Prepare creation code with constructor arguments
        bytes memory creationCode = abi.encodePacked(
            type(UniversalJitHook).creationCode,
            constructorArgs
        );

        // Deploy the hook using CREATE2 via the CREATE2 deployer proxy
        // The CREATE2 deployer proxy at 0x4e59b44847b379578588920cA78FbF26c0B4956C
        // accepts bytecode and salt, and deploys using CREATE2
        vm.broadcast();
        // Deploy Hook
        UniversalJitHook hook = new UniversalJitHook{salt: salt}(IPoolManager(poolManager), IMinimalJITOracle(oracle), IMinimalMerchantController(merchantController), IERC20(pairToken), merchant, merchant);

        // Validate deployed address matches expected address
        require(
            address(hook) == expectedAddress,
            "DeployHook: deployed address does not match expected address"
        );
        console.log("Deployed hook address:", address(hook));
        console.log("Address validation passed");

        // Validate flags on deployed address
        uint160 deployedFlags = uint160(address(hook)) & Hooks.ALL_HOOK_MASK;
        require(
            deployedFlags == expectedFlags,
            "DeployHook: deployed address flags do not match expected flags"
        );
        console.log("Flags validation on deployed address passed");

        console.log("Deployment successful!");
    }
}

