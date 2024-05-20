// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {DutchOrderReactor} from "UniswapX/src/reactors/DutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

contract DeployAggregatorScript is BaseScript {
    function run(address permit2, address multisig) public returns (address reactorAddr, address quoterAddr) {
        vm.startBroadcast(deployerKey);

        DutchOrderReactor reactor = new DutchOrderReactor(IPermit2(permit2), multisig);
        OrderQuoter quoter = new OrderQuoter();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }
}
