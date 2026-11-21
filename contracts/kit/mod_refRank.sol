// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 师徒榜（排行奖）·周期滚动版：每 7 天结算一轮，前 10 名按 40/20/12/8/6/4/3/3/2/2% 分当期税池
/// 毕业 = 第一轮结算（A2）；毕业后合成钩子继续记账，每周滚动永续
contract RefRankMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;
    uint256 public period;         // 周期时长（秒），默认 7 天
    uint256 public periodStart;    // 当前周期起点
    uint256 public round;          // 已结算轮数

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public invites;     // 本周期直推有效人数
    address[] public recruiters;                   // 本周期有过直推的人
    mapping(address => bool) public isRecruiter;

    event Bind(address indexed downline, address indexed upline, uint256 amount);
    event RankPaid(uint256 round, uint256 place, address indexed who, uint256 amount);
    event RoundRolled(uint256 round, uint256 start);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 days_ = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        period = (days_ == 0 ? 7 : days_) * 1 days;
        periodStart = block.timestamp;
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

    /// 转账绑定：转 ≥1 枚给未绑定的新地址，转账人成为其上级
    function onTransfer(address from, address to, uint256 v) external onlyToken {
        if (from == address(0) || to == address(0) || from == to) return;
        if (v < 1e18) return;
        if (bound[to] || hasBought[to]) return;
        bound[to] = true;
        referrer[to] = from;
        emit Bind(to, from, v);
    }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        _roll();
        hasBought[buyer] = true;
        address up = referrer[buyer];
        if (up == address(0) || paid == 0) return;
        invites[up] += 1;
        if (!isRecruiter[up] && recruiters.length < 500) { isRecruiter[up] = true; recruiters.push(up); }   // 审计 C1 上限
    }

    function onSell(address, uint256, uint256) external override onlyToken { _roll(); }

    /// 毕业 = 第一轮结算（A2）：结算内盘期成绩，之后每周滚动
    function onGraduated(address, uint256) external override onlyToken { _roll(); }

    function _roll() internal {
        if (block.timestamp < periodStart + period) return;
        _settleRound();
        periodStart = block.timestamp;
    }

    function _settleRound() internal {
        uint256 total = pot;
        uint8[10] memory pct = [40,20,12,8,6,4,3,3,2,2];
        // 单遍 top-10：O(N)，避免 10×N 双层循环在成员多时 OOG（审计 C1）
        address[10] memory topA;
        uint256[10] memory topV;
        uint256 filled = 0;
        for (uint256 i = 0; i < recruiters.length; i++) {
            address r = recruiters[i];
            if (r == address(0)) continue;
            uint256 v = invites[r];
            if (v == 0) continue;
            uint256 pos = filled < 10 ? filled : 10;
            while (pos > 0 && topV[pos - 1] < v) { pos--; }
            if (pos < 10) {
                for (uint256 k = 9; k > pos; k--) { topA[k] = topA[k - 1]; topV[k] = topV[k - 1]; }
                topA[pos] = r;
                topV[pos] = v;
                if (filled < 10) filled++;
            }
        }
        for (uint256 place = 0; place < filled; place++) {
            uint256 amt = total * pct[place] / 100;
            if (amt > pot) amt = pot;
            if (amt == 0) continue;
            pot -= amt;
            (bool ok,) = topA[place].call{value: amt}("");
            if (!ok) pot += amt;
            emit RankPaid(round + 1, place + 1, topA[place], amt);
        }
        // 清零本周期成绩，绑定关系保留
        for (uint256 i = 0; i < recruiters.length; i++) {
            address r = recruiters[i];
            invites[r] = 0;
            isRecruiter[r] = false;
        }
        recruiters = new address[](0);
        round += 1;
        emit RoundRolled(round, periodStart);
    }

    receive() external payable {}
}
