// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {UpgradeableBeacon} from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import {BeaconProxy} from "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {WithdrawalQueue} from "./WithdrawalQueue.sol";

contract WithdrawalQueueFactory is Ownable {
    UpgradeableBeacon public immutable beacon;
    
    mapping(address => address[]) public vaultToQueues;
    mapping(address => bool) public isValidQueue;
    
    address[] public allQueues;

    event WithdrawalQueueDeployed(
        address indexed vault,
        address indexed token,
        address indexed queueAddress,
        uint256 queueIndex
    );

    event ImplementationUpgraded(address indexed newImplementation);

    constructor(address _implementation) Ownable(msg.sender) {
        beacon = new UpgradeableBeacon(_implementation, address(this));
    }

    function deployWithdrawalQueue(
        address _vault,
        address _token
    ) external returns (address) {
        require(_vault != address(0), "Vault address cannot be zero");
        require(_token != address(0), "Token address cannot be zero");

        // Deploy beacon proxy
        BeaconProxy proxy = new BeaconProxy(
            address(beacon),
            abi.encodeWithSelector(
                WithdrawalQueue.initialize.selector,
                _vault,
                _token
            )
        );

        address queueAddress = address(proxy);
        
        // Update mappings and arrays
        vaultToQueues[_vault].push(queueAddress);
        isValidQueue[queueAddress] = true;
        allQueues.push(queueAddress);

        emit WithdrawalQueueDeployed(
            _vault,
            _token,
            queueAddress,
            allQueues.length - 1
        );

        return queueAddress;
    }

    function upgradeImplementation(address _newImplementation) external onlyOwner {
        require(_newImplementation != address(0), "Implementation cannot be zero address");
        
        beacon.upgradeTo(_newImplementation);
        
        emit ImplementationUpgraded(_newImplementation);
    }

    function getImplementation() external view returns (address) {
        return beacon.implementation();
    }

    function getQueuesForVault(address _vault) external view returns (address[] memory) {
        return vaultToQueues[_vault];
    }

    function getQueueCount() external view returns (uint256) {
        return allQueues.length;
    }

    function getQueueAtIndex(uint256 _index) external view returns (address) {
        require(_index < allQueues.length, "Index out of bounds");
        return allQueues[_index];
    }

    function getAllQueues() external view returns (address[] memory) {
        return allQueues;
    }

    function getBeaconAddress() external view returns (address) {
        return address(beacon);
    }
}