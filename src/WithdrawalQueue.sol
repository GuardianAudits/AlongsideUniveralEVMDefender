// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {IWithdrawalQueue} from "./interfaces/IWithdrawalQueue.sol";

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {IERC20} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ERC721Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC721/ERC721Upgradeable.sol";

contract WithdrawalQueue is IWithdrawalQueue, Initializable, ERC721Upgradeable {
    using SafeERC20 for IERC20;

    event WithdrawalRequested(
        address indexed requester,
        uint256 indexed withdrawalId,
        uint256 amount,
        uint256 price
    );
    
    event WithdrawalFinalized(
        uint256 indexed upToWithdrawalId,
        uint256 amountFulfilled
    );

    event WithdrawalClaimed(
        address indexed claimer,
        uint256 indexed withdrawalId,
        uint256 amountClaimed
    );

    struct WithdrawalRequest {
        address requester;
        uint256 amount;
        uint256 price;
        uint256 accumulatedAmount;
        bool isClaimed;
    }

    address public owner;
    address public vault;
    address public token;

    uint256 public latestFinalizedId;
    WithdrawalRequest[] public withdrawalRequests;

    modifier onlyOwner() {
        require(msg.sender == owner, "Caller is not the owner");
        _;
    }

    modifier onlyVault() {
        require(msg.sender == vault, "Caller is not the vault");
        _;
    }

    constructor() {
        _disableInitializers();
    }

    function initialize(address _vault, address _token) external initializer {
        __ERC721_init("Withdrawal_Queue_Receipt", "WQR");
        
        require(_vault != address(0), "Vault address cannot be zero");
        require(_token != address(0), "Token address cannot be zero");

        owner = msg.sender;
        vault = _vault;
        token = _token;
    }

    function requestWithdraw(address _to, uint256 _amount, uint256 _price) onlyVault external returns (uint256) {
        require(_amount > 0, "Amount must be greater than zero");
        require(_to != address(0), "Recipient address cannot be zero");
        require(_price > 0, "Price must be greater than zero");

        uint256 accumulatedAmount;
        uint256 withdrawalId = withdrawalRequests.length;

        if (withdrawalId != 0) {
            accumulatedAmount = withdrawalRequests[withdrawalId - 1].accumulatedAmount;
        }

        // Add the new withdrawal request to the queue
        withdrawalRequests.push(WithdrawalRequest({
            requester: _to,
            amount: _amount,
            price: _price,
            accumulatedAmount: accumulatedAmount + _amount,
            isClaimed: false    // TODO: is this needed? we are burning the receipt NFT
        }));

        // Mint a receipt NFT for the withdrawal request
        _safeMint(_to, withdrawalId);

        emit WithdrawalRequested(
            _to,
            withdrawalId,
            _amount,
            _price
        );
        
        return withdrawalId;
    }

    function finalizeWithdraw(uint256 _upToWithdrawalId) onlyOwner external {
        require(_upToWithdrawalId < withdrawalRequests.length, "Invalid withdrawal ID");
        require(_upToWithdrawalId > latestFinalizedId, "Cannot finalize already finalized requests");
        
        // Get the accumulated amount of the latest finalized withdrawal execution
        uint256 fullfilledAmount;
        if (latestFinalizedId != 0) {
            fullfilledAmount = withdrawalRequests[latestFinalizedId].accumulatedAmount;
        }

        // Calculate the amount to fulfill in the current execution
        uint256 amountToFulfill = withdrawalRequests[_upToWithdrawalId].accumulatedAmount - fullfilledAmount;
        latestFinalizedId = _upToWithdrawalId;

        IERC20(token).safeTransferFrom(msg.sender, address(this), amountToFulfill);

        emit WithdrawalFinalized(
            _upToWithdrawalId,
            amountToFulfill
        );
    }

    function claimWithdraw(uint256 _withdrawalId) external {
        require(super.ownerOf(_withdrawalId) == msg.sender, "Caller is not the owner of the withdrawal request");    // TODO: should we allow anyone to claim on behalf of the owner?
        require(_withdrawalId <= latestFinalizedId, "Withdrawal request not finalized yet");
        require(withdrawalRequests[_withdrawalId].isClaimed == false, "Withdrawal already claimed");     // TODO: is this needed? we are burning the receipt NFT
    
        WithdrawalRequest storage request = withdrawalRequests[_withdrawalId];
        
        withdrawalRequests[_withdrawalId].isClaimed = true;  // TODO: is this needed? we are burning the receipt NFT
        _burn(_withdrawalId);

        IERC20(token).safeTransfer(request[_withdrawalId].requester, request[_withdrawalId].amount);

        emit WithdrawalClaimed(
            msg.sender,
            withdrawalId,
            amountToClaim
        );
    }

}
