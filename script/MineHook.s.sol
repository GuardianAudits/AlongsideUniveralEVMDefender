// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {
    HookMiner
} from "lib/uniswap-hooks/lib/v4-periphery/src/utils/HookMiner.sol";
import {UniversalJitHook} from "../src/v4-hook/UniversalJitHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {
    IMinimalJITOracle
} from "../src/v4-hook/interfaces/IMinimalJITOracle.sol";
import {
    IMinimalMerchantController
} from "../src/v4-hook/interfaces/IMinimalMerchantController.sol";
import {
    IERC20
} from "@openzeppelin/uniswap-hooks/src/utils/CurrencySettler.sol";

contract MineHook is Script {

    address constant UNICHAIN_POOL_MANAGER = address(0x1F98400000000000000000000000000000000004);
    address constant TEST_WALLET = address(0xDD2BFf2A942dF7E687D7A16B027A2b4bE13A5dFa);

    function run() public {
        // Define the desired flags
        uint160 flags = uint160(
            Hooks.BEFORE_INITIALIZE_FLAG |
                Hooks.BEFORE_ADD_LIQUIDITY_FLAG |
                Hooks.BEFORE_REMOVE_LIQUIDITY_FLAG |
                Hooks.BEFORE_SWAP_FLAG |
                Hooks.BEFORE_DONATE_FLAG |
                Hooks.BEFORE_SWAP_RETURNS_DELTA_FLAG
        );

        // Define constructor arguments
        // IMPORTANT: These must match the actual deployment arguments for the salt to be valid!
        // Using vm.envOr to allow overriding via environment variables, otherwise using dummy values.
        address poolManager = UNICHAIN_POOL_MANAGER;
        address oracle = address(0x52F3780851f9E1E3f2af2610B3E8fd713e9c5466);
        address merchantController = vm.envOr(
            "MERCHANT_CONTROLLER",
            address(0x1)
        );
        address pairToken = address(0x4298005F8613A036AB635C26Cc01A2A06220E322);
        address merchant = TEST_WALLET;

        console.log("Mining hook with flags:", flags);
        console.log("PoolManager:", poolManager);
        console.log("Oracle:", oracle);
        console.log("MerchantController:", merchantController);
        console.log("PairToken:", pairToken);
        console.log("Owner:", TEST_WALLET);
        console.log("Merchant:", merchant);

        // Encode constructor arguments
        bytes memory constructorArgs = abi.encode(
            IPoolManager(poolManager),
            IMinimalJITOracle(oracle),
            IMinimalMerchantController(merchantController),
            IERC20(pairToken),
            TEST_WALLET,
            TEST_WALLET
        );

        // Mine for a salt
        (address hookAddress, bytes32 salt) = HookMiner.find(
            0x4e59b44847b379578588920cA78FbF26c0B4956C, // CREATE2 Deployer Proxy
            flags,
            type(UniversalJitHook).creationCode,
            constructorArgs
        );

        console.log("Found salt:", vm.toString(salt));
        console.log("Hook address:", hookAddress);
    }
}
