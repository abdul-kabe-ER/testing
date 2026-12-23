// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract EthVault {
    address public immutable owner;

    mapping(address => uint256) private balances;

    bool public paused;
    uint256 private locked = 1;

    error NotOwner();
    error ZeroAmount();
    error InsufficientBalance(uint256 available, uint256 required);
    error VaultPaused();
    error ReentrantCall();
    error TransferFailed();
    error DirectDepositNotAllowed();

    event Deposited(address indexed account, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event Paused(address indexed account);
    event Unpaused(address indexed account);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert VaultPaused();
        _;
    }

    modifier nonReentrant() {
        if (locked != 1) revert ReentrantCall();
        locked = 2;
        _;
        locked = 1;
    }

    constructor() {
        owner = msg.sender;
    }

    receive() external payable {
        revert DirectDepositNotAllowed();
    }

    function deposit() external payable whenNotPaused {
        if (msg.value == 0) revert ZeroAmount();

        balances[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    function withdraw(uint256 amount) external nonReentrant whenNotPaused {
        if (amount == 0) revert ZeroAmount();

        uint256 available = balances[msg.sender];
        if (available < amount) {
            revert InsufficientBalance(available, amount);
        }

        balances[msg.sender] = available - amount;
        emit Withdrawn(msg.sender, amount);

        (bool success,) = msg.sender.call{value: amount}("");
        if (!success) revert TransferFailed();
    }

    function pause() external onlyOwner {
        paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyOwner {
        paused = false;
        emit Unpaused(msg.sender);
    }

    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }

    function getBalance() external view returns (uint256) {
        return address(this).balance;
    }
}
