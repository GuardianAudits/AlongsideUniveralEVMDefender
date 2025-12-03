// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

// Core V4 Contracts
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

// Periphery V4 Contracts
import {IV4Quoter} from "@uniswap/v4-periphery/src/interfaces/IV4Quoter.sol";


// V4 Addresses
address constant UNISWAP_V4_POOL_MANAGER_ADDRESS = address(0x1F98400000000000000000000000000000000004);
address constant UNISWAP_V4_QUOTER_ADDRESS = address(0x333E3C607B141b18fF6de9f258db6e77fE7491E0);

// Universal Addresses
address constant UNIVERSRAL_HOOK_ADDRESS = address(0xfab906bce2c66C552B3348c78c92547931136Aa8);

// V4 Contracts
IPoolManager constant UNISWAP_V4_POOL_MANAGER = IPoolManager(UNISWAP_V4_POOL_MANAGER_ADDRESS);
IV4Quoter constant UNISWAP_V4_QUOTER = IV4Quoter(UNISWAP_V4_QUOTER_ADDRESS);