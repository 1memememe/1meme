// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// Agent ID 门控控制器（配合 KernelV2 的 nftGate 字段）：
/// 内核在买入时 staticcall 本合约的 balanceOf(who)，此时 msg.sender = 代币合约本身。
/// - 未注册窗口的代币：只有 Agent ID 持有者可买
/// - 注册了窗口的代币：openAt 时间到之后，任何人可买（1）；之前仍只有 Agent ID 可买
interface IAgentID { function balanceOf(address) external view returns (uint256); }

contract GateController {
    IAgentID public immutable agentId;
    address public launcher;
    address public owner;
    mapping(address => uint256) public openAt;   // token => 开放时间戳（0=永久 Agent ID 专属）

    error OnlyLauncher();
    error OnlyOwner();

    constructor(address agentId_, address owner_) {
        agentId = IAgentID(agentId_);
        owner = owner_;
    }

    function setLauncher(address launcher_) external {
        if (msg.sender != owner) revert OnlyOwner();
        launcher = launcher_;
    }

    function register(address token, uint256 openAt_) external {
        if (msg.sender != launcher) revert OnlyLauncher();
        openAt[token] = openAt_;
    }

    /// 内核调用：msg.sender = 代币合约
    function balanceOf(address who) external view returns (uint256) {
        uint256 open = openAt[msg.sender];
        if (open != 0 && block.timestamp >= open) return 1;
        return agentId.balanceOf(who) > 0 ? 1 : 0;
    }
}
