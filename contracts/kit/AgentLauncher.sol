// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// 1meme Agent ID 发币入口（包装器）
/// 作用：只有持有 Agent ID（ERC-721，balanceOf>0）的地址才能通过本合约发币；
/// 创建者强制 = 调用者（防止别人冒用参数抢跑），平台费地址由部署时固定。
interface ILaunchpadV20 {
    function deploy(bytes calldata code, bytes calldata args, bytes32 salt) external payable returns (address);
    function creationFee() external view returns (uint256);
}

struct ModReq { address impl; bytes initData; }

interface GateController {
    function register(address token, uint256 openAt_) external;
}

interface IAgentID {
    function balanceOf(address owner) external view returns (uint256);
}

contract AgentLauncher {
    struct P {
        uint16 buyTaxBps;
        uint16 sellTaxBps;
        uint16 transferTaxBps;
        uint16 decayDays;
        uint16 progTaxEndBps;
        uint16 holdDays;
        uint16 holdDiscountBps;
        uint16 maxTxBps;
        uint16 maxWalletBps;
        uint16 snipeBlocks;
        uint256 snipeMaxWei;
        uint16 referralBps;
        uint16 moduleBps;
        uint16 cliffDays;
        uint16 vestDays;
        uint16 vestBps;
        uint64 whitelistUntil;
        uint256 gradTarget;
        address[] recips;
        uint16[] shares;
        uint16[] moduleShares;
        uint16 lpBps;
        uint16 burnBps;
        uint16 rampDays;
        uint16 rampStartBps;
        address nftGate;
        uint256 burnAtQuote;
        uint16 burnAtBps;
    }

    ILaunchpadV20 public immutable factory;
    IAgentID public immutable agentId;
    address public immutable platform;
    GateController public immutable gate;

    event AgentLaunch(address indexed creator, address indexed token, bytes32 codeHash);

    error NeedAgentId();
    error FeeTooLow();

    constructor(address factory_, address agentId_, address platform_, address gate_) {
        factory = ILaunchpadV20(factory_);
        agentId = IAgentID(agentId_);
        platform = platform_;
        gate = GateController(gate_);
    }

    /// 唯一入口：持有 Agent ID 才能发币；creator 强制为 msg.sender
    function launch(
        bytes calldata code,
        string calldata name,
        string calldata symbol,
        string calldata meta,
        address router,
        P calldata p,
        address[] calldata moduleImpls,
        bytes[] calldata moduleInitData,
        bytes32 salt,
        uint64 windowMinutes
    ) external payable returns (address token) {
        if (agentId.balanceOf(msg.sender) == 0) revert NeedAgentId();
        uint256 fee = factory.creationFee();
        if (msg.value < fee) revert FeeTooLow();
        require(moduleImpls.length == moduleInitData.length && moduleImpls.length <= 4, "mods");

        // 从本入口发的币：内盘（毕业前）只允许 Agent ID 持有者买入。
        // 强制覆盖 nftGate，防止调用者传 0 绕过。
        // windowMinutes > 0：用 GateController（到期后任何人可买）；= 0：永久 Agent ID 专属。
        P memory pp = p;
        pp.nftGate = windowMinutes > 0 ? address(gate) : address(agentId);

        ModReq[] memory reqs = new ModReq[](moduleImpls.length);
        for (uint256 i = 0; i < moduleImpls.length; i++) {
            reqs[i] = ModReq(moduleImpls[i], moduleInitData[i]);
        }

        bytes memory args = abi.encode(name, symbol, meta, msg.sender, platform, router, pp, reqs);
        token = factory.deploy{value: fee}(code, args, salt);
        if (windowMinutes > 0) {
            gate.register(token, block.timestamp + uint256(windowMinutes) * 1 minutes);
        }
        emit AgentLaunch(msg.sender, token, keccak256(code));

        // 多余 BNB 退给调用者（工厂只收创建费，多余的不能留在合约里）
        uint256 refund = msg.value - fee;
        if (refund > 0) {
            (bool ok, ) = msg.sender.call{value: refund}("");
            require(ok, "refund");
        }
    }

    /// 只读：本入口的创建费
    function creationFee() external view returns (uint256) {
        return factory.creationFee();
    }
}
