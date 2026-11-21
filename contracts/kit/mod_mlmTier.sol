// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 三级返佣：直推 1%、间推 0.5%、三推 0.25%（买家单笔金额计，税池出资）
contract MlmTierMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public earned;

    event Tier(address indexed who, uint256 level, uint256 amount);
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

    function _pay(address to, uint256 want, uint256 level) internal {
        if (to == address(0)) return;
        uint256 amt = pot >= want ? want : pot;
        if (amt == 0) return;
        pot -= amt;
        earned[to] += amt;
        (bool ok,) = to.call{value: amt}("");
        if (!ok) pot += amt;
        emit Tier(to, level, amt);
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        hasBought[buyer] = true;
        address l1 = referrer[buyer];
        if (l1 == address(0)) return;
        _pay(l1, paid / 100, 1);                              // 1%
        address l2 = referrer[l1];
        if (l2 != address(0)) _pay(l2, paid / 200, 2);                 // 0.5%
        address l3 = referrer[l2];
        if (l3 != address(0)) _pay(l3, paid / 400, 3);                 // 0.25%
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
