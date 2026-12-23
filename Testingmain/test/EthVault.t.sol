// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {EthVault} from "../src/EthVault.sol";

contract EthVaultTest is Test {
    event Deposited(address indexed account, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event Paused(address indexed account);
    event Unpaused(address indexed account);

    EthVault vault;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        vault = new EthVault();
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    function _deposit(address account, uint256 amount) internal {
        vm.prank(account);
        vault.deposit{value: amount}();
    }

    function test_ConstructorSetsOwner() public view {
        assertEq(vault.owner(), address(this));
    }

    function test_DepositUpdatesBalanceAndEmitsEvent() public {
        vm.expectEmit(true, false, false, true);
        emit Deposited(alice, 2 ether);

        _deposit(alice, 2 ether);

        assertEq(vault.balanceOf(alice), 2 ether);
        assertEq(vault.getBalance(), 2 ether);
    }

    function test_RevertWhen_DepositIsZero() public {
        vm.prank(alice);
        vm.expectRevert(EthVault.ZeroAmount.selector);
        vault.deposit();
    }

    function test_RevertWhen_ReceivingDirectEth() public {
        (bool success,) = address(vault).call{value: 1 ether}("");
        assertFalse(success);
    }

    function test_WithdrawUpdatesBalanceAndTransfersEth() public {
        _deposit(alice, 3 ether);
        uint256 balanceBefore = alice.balance;

        vm.expectEmit(true, false, false, true);
        emit Withdrawn(alice, 1 ether);

        vm.prank(alice);
        vault.withdraw(1 ether);

        assertEq(vault.balanceOf(alice), 2 ether);
        assertEq(vault.getBalance(), 2 ether);
        assertEq(alice.balance, balanceBefore + 1 ether);
    }

    function test_RevertWhen_WithdrawIsZero() public {
        vm.prank(alice);
        vm.expectRevert(EthVault.ZeroAmount.selector);
        vault.withdraw(0);
    }

    function test_RevertWhen_WithdrawExceedsBalance() public {
        _deposit(alice, 1 ether);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(EthVault.InsufficientBalance.selector, 1 ether, 2 ether));
        vault.withdraw(2 ether);
    }

    function test_PauseAndUnpauseByOwner() public {
        vm.expectEmit(true, false, false, false);
        emit Paused(address(this));
        vault.pause();
        assertTrue(vault.paused());

        vm.prank(alice);
        vm.expectRevert(EthVault.NotOwner.selector);
        vault.pause();

        vm.expectEmit(true, false, false, false);
        emit Unpaused(address(this));
        vault.unpause();
        assertFalse(vault.paused());
    }

    function test_RevertWhen_DepositingWhilePaused() public {
        vault.pause();

        vm.prank(alice);
        vm.expectRevert(EthVault.VaultPaused.selector);
        vault.deposit{value: 1 ether}();
    }

    function test_RevertWhen_WithdrawingWhilePaused() public {
        _deposit(alice, 1 ether);
        vault.pause();

        vm.prank(alice);
        vm.expectRevert(EthVault.VaultPaused.selector);
        vault.withdraw(1 ether);
    }

    function test_RejectedEtherTransferRollsBackWithdrawal() public {
        RejectedEtherRecipient recipient = new RejectedEtherRecipient(vault);
        vm.deal(address(recipient), 1 ether);

        vm.prank(address(recipient));
        vault.deposit{value: 1 ether}();

        vm.prank(address(recipient));
        vm.expectRevert(EthVault.TransferFailed.selector);
        vault.withdraw(1 ether);

        assertEq(vault.balanceOf(address(recipient)), 1 ether);
        assertEq(vault.getBalance(), 1 ether);
    }

    function test_ReentrancyIsBlocked() public {
        ReentrantDeposit attacker = new ReentrantDeposit(vault);
        vm.deal(address(attacker), 2 ether);

        attacker.attack{value: 1 ether}();

        assertTrue(attacker.reentrancyBlocked());
        assertEq(attacker.reentrancyError(), EthVault.ReentrantCall.selector);
        assertEq(attacker.attackCount(), 1);
        assertEq(vault.balanceOf(address(attacker)), 0);
        assertEq(vault.getBalance(), 0);
    }

    function testFuzz_Deposit(uint96 rawAmount) public {
        uint256 amount = bound(uint256(rawAmount), 1, 100 ether);
        vm.deal(alice, amount);

        _deposit(alice, amount);

        assertEq(vault.balanceOf(alice), amount);
        assertEq(vault.getBalance(), amount);
    }

    function testFuzz_DepositAccountingMultipleUsers(uint96 rawAlice, uint96 rawBob) public {
        uint256 aliceAmount = bound(uint256(rawAlice), 1, 50 ether);
        uint256 bobAmount = bound(uint256(rawBob), 1, 50 ether);

        vm.deal(alice, aliceAmount);
        vm.deal(bob, bobAmount);
        _deposit(alice, aliceAmount);
        _deposit(bob, bobAmount);

        assertEq(vault.balanceOf(alice), aliceAmount);
        assertEq(vault.balanceOf(bob), bobAmount);
        assertEq(vault.getBalance(), aliceAmount + bobAmount);
    }

    function testFuzz_Withdraw(uint96 rawDeposit, uint96 rawWithdrawal) public {
        uint256 deposited = bound(uint256(rawDeposit), 1, 100 ether);
        uint256 withdrawn = bound(uint256(rawWithdrawal), 1, deposited);
        vm.deal(alice, deposited);

        _deposit(alice, deposited);
        vm.prank(alice);
        vault.withdraw(withdrawn);

        assertEq(vault.balanceOf(alice), deposited - withdrawn);
        assertEq(vault.getBalance(), deposited - withdrawn);
    }

    function testFuzz_WithdrawCannotOverdraw(uint96 rawDeposit, uint96 rawExtra) public {
        uint256 deposited = bound(uint256(rawDeposit), 1, 100 ether);
        uint256 requested = deposited + bound(uint256(rawExtra), 1, 100 ether);
        vm.deal(alice, deposited);
        _deposit(alice, deposited);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(EthVault.InsufficientBalance.selector, deposited, requested));
        vault.withdraw(requested);

        assertEq(vault.balanceOf(alice), deposited);
        assertEq(vault.getBalance(), deposited);
    }
}

contract EthVaultInvariantTest is StdInvariant, Test {
    EthVault public vault;
    EthVaultHandler public handler;

    address alice = makeAddr("invariant-alice");
    address bob = makeAddr("invariant-bob");
    address carol = makeAddr("invariant-carol");

    function setUp() public {
        vault = new EthVault();
        handler = new EthVaultHandler(vault);
        targetContract(address(handler));
    }

    function invariant_VaultBalanceMatchesUserBalances() public view {
        uint256 accounted = handler.ghostDeposits() - handler.ghostWithdrawals();
        uint256 userBalances = vault.balanceOf(alice) + vault.balanceOf(bob) + vault.balanceOf(carol);
        assertEq(vault.getBalance(), accounted);
        assertEq(vault.getBalance(), userBalances);
    }

    function invariant_AccountsNeverNegative() public view {
        assertGe(vault.balanceOf(alice), 0);
        assertGe(vault.balanceOf(bob), 0);
        assertGe(vault.balanceOf(carol), 0);
    }
}

contract EthVaultHandler is Test {
    EthVault public vault;
    address[] public actors;

    uint256 public ghostDeposits;
    uint256 public ghostWithdrawals;

    constructor(EthVault _vault) {
        vault = _vault;
        actors.push(makeAddr("invariant-alice"));
        actors.push(makeAddr("invariant-bob"));
        actors.push(makeAddr("invariant-carol"));
    }

    function deposit(uint256 actorSeed, uint256 amount) external {
        if (vault.paused()) return;

        address actor = actors[actorSeed % actors.length];
        amount = bound(amount, 1, 10 ether);
        vm.deal(actor, amount);

        vm.prank(actor);
        vault.deposit{value: amount}();
        ghostDeposits += amount;
    }

    function withdraw(uint256 actorSeed, uint256 amount) external {
        if (vault.paused()) return;

        address actor = actors[actorSeed % actors.length];
        uint256 available = vault.balanceOf(actor);
        if (available == 0) return;

        amount = bound(amount, 1, available);
        vm.prank(actor);
        vault.withdraw(amount);
        ghostWithdrawals += amount;
    }
}

contract RejectedEtherRecipient {
    EthVault public vault;

    constructor(EthVault _vault) {
        vault = _vault;
    }

    receive() external payable {
        revert("Ether rejected");
    }
}

contract ReentrantDeposit {
    EthVault public vault;
    bool public reentrancyBlocked;
    bytes4 public reentrancyError;
    uint256 public attackCount;

    constructor(EthVault _vault) {
        vault = _vault;
    }

    function attack() external payable {
        vault.deposit{value: msg.value}();
        vault.withdraw(msg.value);
    }

    receive() external payable {
        attackCount++;
        (bool success, bytes memory returnData) = address(vault).call(abi.encodeCall(EthVault.withdraw, (msg.value)));

        reentrancyBlocked = !success;
        if (!success && returnData.length >= 4) {
            bytes4 errorSelector;
            assembly {
                errorSelector := mload(add(returnData, 32))
            }
            reentrancyError = errorSelector;
        }
    }
}
