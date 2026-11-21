// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 复投解锁：直推买入的 2% 先冻结给上级，上级「自己再买一次」才解锁发放（强制复投）
contract ReinvestLockMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public pending;   // 冻结中的返佣
    mapping(address => uint256) public unlocked;

    event Frozen(address indexed upline, uint256 amount);
    event Bind(address indexed downline, address indexed upline, uint256 amount);
    event Unlock(address indexed upline, uint256 amount);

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
        // 自己复投 → 解锁冻结的返佣
        if (pending[buyer] > 0 && paid >= 0.005 ether) {
            uint256 amt = pending[buyer];
            pending[buyer] = 0;
            unlocked[buyer] += amt;
            (bool ok,) = buyer.call{value: amt}("");
            if (!ok) pending[buyer] = amt;
            emit Unlock(buyer, amt);
        }
        // 给上级冻结 2%
        address up = referrer[buyer];
        if (up != address(0)) {
            uint256 cut = paid / 50;
            if (cut > pot) cut = pot;
            pot -= cut;
            pending[up] += cut;
            emit Frozen(up, cut);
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
