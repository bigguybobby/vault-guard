// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/VaultGuard.sol";

contract MockToken {
    mapping(address => uint256) public balanceOf;
    function mint(address to, uint256 a) external { balanceOf[to] += a; }
    function transfer(address to, uint256 a) external returns (bool) {
        require(balanceOf[msg.sender] >= a); balanceOf[msg.sender] -= a; balanceOf[to] += a; return true;
    }
}

contract VaultGuardTest is Test {
    VaultGuard vg;
    MockToken token;
    address alice = makeAddr("alice");

    function setUp() public {
        vm.warp(100000);
        vg = new VaultGuard(10 ether, 1 hours);
        vm.deal(address(vg), 100 ether);
        token = new MockToken();
        token.mint(address(vg), 10000e18);
    }

    // ─── Constructor ─────────────────────────────────────────────────
    function test_constructor() public view {
        assertEq(vg.dailyLimit(), 10 ether);
        assertEq(vg.cooldown(), 1 hours);
    }

    function test_constructor_zeroLimit() public {
        vm.expectRevert("zero limit");
        new VaultGuard(0, 0);
    }

    // ─── Send ETH ────────────────────────────────────────────────────
    function test_send() public {
        vg.send(alice, 1 ether);
        assertEq(alice.balance, 1 ether);
    }

    function test_send_zeroAddr() public { vm.expectRevert("zero address"); vg.send(address(0), 1 ether); }
    function test_send_zeroAmount() public { vm.expectRevert("zero amount"); vg.send(alice, 0); }
    function test_send_notOwner() public { vm.prank(alice); vm.expectRevert("not owner"); vg.send(alice, 1 ether); }

    function test_send_dailyLimit() public {
        vg.send(alice, 10 ether);
        vm.warp(block.timestamp + 1 hours); // pass cooldown
        vm.expectRevert("daily limit exceeded");
        vg.send(alice, 1 wei);
    }

    function test_send_dailyReset() public {
        vg.send(alice, 10 ether);
        vm.warp(block.timestamp + 1 days);
        vg.send(alice, 5 ether); // new day, resets
        assertEq(alice.balance, 15 ether);
    }

    function test_send_cooldown() public {
        vg.send(alice, 1 ether);
        vm.expectRevert("cooldown active");
        vg.send(alice, 1 ether);
    }

    function test_send_afterCooldown() public {
        vg.send(alice, 1 ether);
        vm.warp(block.timestamp + 1 hours);
        vg.send(alice, 1 ether);
        assertEq(alice.balance, 2 ether);
    }

    // ─── Whitelist ───────────────────────────────────────────────────
    function test_whitelist() public {
        vg.setWhitelistEnabled(true);
        vm.expectRevert("not whitelisted");
        vg.send(alice, 1 ether);
    }

    function test_whitelist_allowed() public {
        vg.setWhitelistEnabled(true);
        vg.setWhitelist(alice, true);
        vg.send(alice, 1 ether);
        assertEq(alice.balance, 1 ether);
    }

    function test_setWhitelist_zero() public { vm.expectRevert("zero address"); vg.setWhitelist(address(0), true); }

    // ─── Send Token ──────────────────────────────────────────────────
    function test_sendToken() public {
        vg.sendToken(address(token), alice, 500e18);
        assertEq(token.balanceOf(alice), 500e18);
    }

    function test_sendToken_zeroToken() public { vm.expectRevert("zero token"); vg.sendToken(address(0), alice, 100); }

    function test_sendToken_cooldown() public {
        vg.sendToken(address(token), alice, 100e18);
        vm.expectRevert("cooldown active");
        vg.sendToken(address(token), alice, 100e18);
    }

    // ─── Admin ───────────────────────────────────────────────────────
    function test_setDailyLimit() public {
        vg.setDailyLimit(20 ether);
        assertEq(vg.dailyLimit(), 20 ether);
    }

    function test_setDailyLimit_zero() public { vm.expectRevert("zero limit"); vg.setDailyLimit(0); }

    function test_setCooldown() public {
        vg.setCooldown(30 minutes);
        assertEq(vg.cooldown(), 30 minutes);
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_remainingDailyLimit() public {
        assertEq(vg.remainingDailyLimit(), 10 ether);
        vg.send(alice, 3 ether);
        assertEq(vg.remainingDailyLimit(), 7 ether);
    }

    function test_remainingDailyLimit_newDay() public {
        vg.send(alice, 10 ether);
        vm.warp(block.timestamp + 1 days);
        assertEq(vg.remainingDailyLimit(), 10 ether);
    }

    function test_remainingDailyLimit_exhausted() public {
        vg.send(alice, 10 ether);
        assertEq(vg.remainingDailyLimit(), 0);
    }

    receive() external payable {}
}
