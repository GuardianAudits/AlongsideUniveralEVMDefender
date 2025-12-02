// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {MockERC20} from "lib/uniswap-hooks/lib/v4-periphery/lib/v4-core/lib/solmate/src/test/utils/mocks/MockERC20.sol";

contract DeployMockERC20 is Script {
    function run() public {
        // Load deployer key from env: PRIVATE_KEY
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerKey);

        // Deploy a 6-decimal mock token
        MockERC20 token = new MockERC20("Mock USDC", "mUSDC", 6);

        vm.stopBroadcast();

        console.log("Mock USDC (6 decimals) deployed at:", address(token));
    }
}
