// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console2} from "forge-std/Script.sol";
import {WrappedAsset} from "src/WrappedAsset.sol";
import {WrapFactory} from "src/WrapFactory.sol";

contract MockFullDeploymentScript is Script {
    address multisig = address(0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266);
    address witness = address(0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266);
    address minter = address(0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266);
    address burner = address(0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266);

    function setUp() public {}

    function run() public {
        vm.startBroadcast(msg.sender);

        WrappedAsset implementation = new WrappedAsset();
        WrapFactory factory = new WrapFactory(
            address(implementation),
            multisig
        );

        address beacon = address(factory.beacon());
        address wrappedSOL = deployToken(factory, "Solana (Universal)", "uSOL");
        address wrappedDOGE = deployToken(
            factory,
            "Dogecoin (Universal)",
            "uDOGE"
        );
        console2.log("Wrap Factory: ", address(factory));
        console2.log("Upgradeable Beacon: ", beacon);
        console2.log("Wrapped SOL: ", wrappedSOL);
        console2.log("Wrapped DOGE: ", wrappedDOGE);
        vm.stopBroadcast();
    }

    function deployToken(
        WrapFactory factory,
        string memory name,
        string memory symbol
    ) public returns (address) {
        bytes32 salt = keccak256(abi.encodePacked(name, symbol));
        WrappedAsset wrappedAsset = WrappedAsset(
            factory.deployBeaconProxy(name, symbol, salt)
        );
        wrappedAsset.grantRole(wrappedAsset.MINTER_ROLE(), minter);
        wrappedAsset.grantRole(wrappedAsset.BURNER_ROLE(), burner);
        wrappedAsset.grantRole(wrappedAsset.WITNESS_ROLE(), witness);
        wrappedAsset.setMintLimit(minter, 100e18);
        wrappedAsset.setMintLimit(witness, 100e18);
        return address(wrappedAsset);
    }
}
