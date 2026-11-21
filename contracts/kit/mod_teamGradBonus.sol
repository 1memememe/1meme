// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 团队奖·周期滚动版：每 7 天结算一轮，团队业绩（3 级内累计买入）前三名分池 50%/30%/20%
/// 毕业 = 第一轮结算（A2）；毕业后合成钩子继续记账，每周滚动永续
contract TeamGradBonusMod is IModule {
    address public token;
    bool public initialized;
    uint256 public pot;
    uint256 public period;         // 周期时长（秒），默认 7 天
    uint256 public periodStart;
    uint256 public round;

    mapping(address => address) public referrer;
    mapping(address => bool) public bound;
    mapping(address => bool) public hasBought;
    mapping(address => uint256) public teamVolume;   // 本周期 3 级内累计买入
    address[] public members;
    mapping(address => bool) public joined;

    event Bind(address indexed downline, address indexed upline, uint256 amount);
    event TeamPaid(uint256 round, uint256 place, address indexed who, uint256 volume, uint256 amount);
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

    function _join(address who) internal {
        if (!joined[who] && members.length < 250) { joined[who] = true; members.push(who); }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        _roll();
        hasBought[buyer] = true;
        _join(buyer);
        // 向上 3 级累加本周期团队业绩
        address up = referrer[buyer];
        for (uint256 lv = 0; lv < 3 && up != address(0); lv++) {
            teamVolume[up] += paid;
            _join(up);
            up = referrer[up];
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken { _roll(); }

    /// 毕业 = 第一轮结算（A2）
    function onGraduated(address, uint256) external override onlyToken { _roll(); }

    function _roll() internal {
        if (block.timestamp < periodStart + period) return;
        _settleRound();
        periodStart = block.timestamp;
    }

    function _settleRound() internal {
        uint256 total = pot;
        uint8[3] memory pct = [50, 30, 20];
        // 单遍 top-3：O(N)（审计 C1）
        address[3] memory topA;
        uint256[3] memory topV;
        uint256 filled = 0;
        for (uint256 i = 0; i < members.length; i++) {
            address m = members[i];
            uint256 v = teamVolume[m];
            if (v == 0) continue;
            uint256 pos = filled < 3 ? filled : 3;
            while (pos > 0 && topV[pos - 1] < v) { pos--; }
            if (pos < 3) {
                for (uint256 k = 2; k > pos; k--) { topA[k] = topA[k - 1]; topV[k] = topV[k - 1]; }
                topA[pos] = m;
                topV[pos] = v;
                if (filled < 3) filled++;
            }
        }
        for (uint256 place = 0; place < filled; place++) {
            uint256 amt = total * pct[place] / 100;
            if (amt > pot) amt = pot;
            if (amt == 0) continue;
            pot -= amt;
            (bool ok,) = topA[place].call{value: amt}("");
            if (!ok) pot += amt;
            emit TeamPaid(round + 1, place + 1, topA[place], topV[place], amt);
        }
        // 清零本周期业绩，绑定关系保留
        for (uint256 i = 0; i < members.length; i++) {
            teamVolume[members[i]] = 0;
            joined[members[i]] = false;
        }
        members = new address[](0);
        round += 1;
        emit RoundRolled(round, periodStart);
    }

    receive() external payable {}
}
