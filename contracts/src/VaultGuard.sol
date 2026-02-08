// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title VaultGuard — Wallet with spending limits, cooldowns, and whitelisted destinations
interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address) external view returns (uint256);
}

contract VaultGuard {
    address public owner;
    uint256 public dailyLimit;
    uint256 public spentToday;
    uint256 public lastDay;
    uint256 public cooldown; // seconds between transfers
    uint256 public lastTransfer;

    mapping(address => bool) public whitelisted;
    bool public whitelistEnabled;

    event Transfer(address indexed to, uint256 amount);
    event TokenTransfer(address indexed token, address indexed to, uint256 amount);
    event WhitelistUpdated(address indexed addr, bool status);
    event LimitUpdated(uint256 newLimit);
    event CooldownUpdated(uint256 newCooldown);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }

    constructor(uint256 _dailyLimit, uint256 _cooldown) {
        require(_dailyLimit > 0, "zero limit");
        owner = msg.sender;
        dailyLimit = _dailyLimit;
        cooldown = _cooldown;
        lastDay = block.timestamp / 1 days;
    }

    receive() external payable {}

    function send(address _to, uint256 _amount) external onlyOwner {
        require(_to != address(0), "zero address");
        require(_amount > 0, "zero amount");
        _checkWhitelist(_to);
        _checkCooldown();
        _checkLimit(_amount);

        (bool ok,) = _to.call{value: _amount}("");
        require(ok, "transfer failed");
        emit Transfer(_to, _amount);
    }

    function sendToken(address _token, address _to, uint256 _amount) external onlyOwner {
        require(_token != address(0), "zero token");
        require(_to != address(0), "zero address");
        require(_amount > 0, "zero amount");
        _checkWhitelist(_to);
        _checkCooldown();

        require(IERC20(_token).transfer(_to, _amount), "transfer failed");
        emit TokenTransfer(_token, _to, _amount);
    }

    function setWhitelist(address _addr, bool _status) external onlyOwner {
        require(_addr != address(0), "zero address");
        whitelisted[_addr] = _status;
        emit WhitelistUpdated(_addr, _status);
    }

    function setWhitelistEnabled(bool _enabled) external onlyOwner {
        whitelistEnabled = _enabled;
    }

    function setDailyLimit(uint256 _limit) external onlyOwner {
        require(_limit > 0, "zero limit");
        dailyLimit = _limit;
        emit LimitUpdated(_limit);
    }

    function setCooldown(uint256 _cd) external onlyOwner {
        cooldown = _cd;
        emit CooldownUpdated(_cd);
    }

    function remainingDailyLimit() external view returns (uint256) {
        uint256 today = block.timestamp / 1 days;
        if (today != lastDay) return dailyLimit;
        if (spentToday >= dailyLimit) return 0;
        return dailyLimit - spentToday;
    }

    function _checkWhitelist(address _to) internal view {
        if (whitelistEnabled) {
            require(whitelisted[_to], "not whitelisted");
        }
    }

    function _checkCooldown() internal {
        if (cooldown > 0) {
            require(block.timestamp >= lastTransfer + cooldown, "cooldown active");
        }
        lastTransfer = block.timestamp;
    }

    function _checkLimit(uint256 _amount) internal {
        uint256 today = block.timestamp / 1 days;
        if (today != lastDay) { spentToday = 0; lastDay = today; }
        spentToday += _amount;
        require(spentToday <= dailyLimit, "daily limit exceeded");
    }
}
