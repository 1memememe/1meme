// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 三三复制出局：直推满 3 个有效买家即「出局」，从税池领 0.02 BNB，可循环
contract MlmThreeMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public count;      // 已计数人头
    mapping(address => uint256) public cycles;     // 出局次数

    event Team3(address indexed upline, uint256 cycle, uint256 amount);
    event Bind(address indexed downline, address indexed upline, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    /// 推广员批量绑定自己的下线（买家未买过才有效，零签名摩擦）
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
        if (up == address(0) || paid < 0.01 ether) return;
        count[up] += 1;
        if (count[up] % 3 == 0) {
            uint256 want = 0.02 ether;
            uint256 amt = pot >= want ? want : pot;
            if (amt == 0) return;
            pot -= amt;
            cycles[up] += 1;
            (bool ok,) = up.call{value: amt}("");
            if (!ok) pot += amt;
            emit Team3(up, cycles[up], amt);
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
