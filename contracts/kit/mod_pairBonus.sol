// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 双轨对碰：下线轮流进左/右腿，两腿都有未碰人头即「碰」一次，发 0.01 BNB
contract PairBonusMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public leftLeg;
    mapping(address => uint256) public rightLeg;
    mapping(address => uint256) public pairs;

    event Pair(address indexed who, uint256 pairNo, uint256 amount);
    event Bind(address indexed downline, address indexed upline, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function bindBatch(address[] calldata users) external {
        for (uint256 i = 0; i < users.length; i++) {
            address u = users[i];
            if (u != msg.sender && !bound[u] && !hasBought[u]) {
                bound[u] = true;
                referrer[u] = msg.sender;
            }
        }
    }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        hasBought[buyer] = true;
        address up = referrer[buyer];
        if (up == address(0) || paid < 0.005 ether) return;
        // 腿少的一边进人
        if (leftLeg[up] <= rightLeg[up]) { leftLeg[up] += 1; } else { rightLeg[up] += 1; }
        if (leftLeg[up] >= 1 && rightLeg[up] >= 1) {
            leftLeg[up] -= 1;
            rightLeg[up] -= 1;
            uint256 want = 0.01 ether;
            uint256 amt = pot >= want ? want : pot;
            if (amt == 0) return;
            pot -= amt;
            pairs[up] += 1;
            (bool ok,) = up.call{value: amt}("");
            if (!ok) pot += amt;
            emit Pair(up, pairs[up], amt);
        }
    }


    /// 转账绑定：给从未绑定、从未买过的地址转 ≥1 枚本币，转账人自动成为其上级（仅本币有效）
    function onTransfer(address from, address to, uint256 v) external onlyToken {
        if (from == address(0) || to == address(0) || from == to) return;
        if (v < 1e18) return;
        if (bound[to] || hasBought[to]) return;
        bound[to] = true;
        referrer[to] = from;
        emit Bind(to, from, v);
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
