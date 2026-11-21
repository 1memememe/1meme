// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 衰减分红·实时版：持仓权重随时间线性衰减（越早持有、持有越久权重越高），
/// 每笔税实时按权重分红，内盘/毕业后随时领取
contract DecayDividendMod is IModule {
    address public token;
    bool public initialized;
    uint256 public halfLife;      // 权重减半的天数

    uint256 public accPerShare;   // 每 1 wei 权重累计分红 ×1e18
    uint256 public totalWeight;
    uint256 public carry;

    mapping(address => uint256) public weight;
    mapping(address => uint256) public lastSet;
    mapping(address => uint256) public debt;
    mapping(address => uint256) public pending;
    mapping(address => uint256) public totalClaimed;
    address[] public members;
    mapping(address => bool) public joined;

    event Claimed(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 d = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        halfLife = (d == 0 ? 7 : d) * 1 days;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken {
        uint256 amt = msg.value;
        if (amt == 0) return;
        if (totalWeight == 0) { carry += amt; return; }
        accPerShare += (carry + amt) * 1e18 / totalWeight;
        carry = 0;
    }

    function onBuy(address buyer, uint256 tokensOut, uint256) external override onlyToken {
        uint256 before = weight[buyer];
        _settleWeight(buyer);
        weight[buyer] += tokensOut;
        totalWeight += tokensOut;
        // 首个持有人承接挂账分红
        if (carry > 0 && before == 0 && weight[buyer] > 0) { pending[buyer] += carry; carry = 0; }
        lastSet[buyer] = block.timestamp;
        debt[buyer] = weight[buyer] * accPerShare / 1e18;
        if (!joined[buyer] && members.length < 250) { joined[buyer] = true; members.push(buyer); }
    }

    function onSell(address seller, uint256 tokensIn, uint256) external override onlyToken {
        _settleWeight(seller);
        uint256 w = weight[seller];
        uint256 cut = tokensIn > w ? w : tokensIn;
        weight[seller] = w - cut;
        totalWeight -= cut;
        lastSet[seller] = block.timestamp;
        debt[seller] = weight[seller] * accPerShare / 1e18;
    }

    function onGraduated(address, uint256) external override onlyToken {
        // 毕业不结算（实时制），仅对全员做一次衰减对齐
        for (uint256 i = 0; i < members.length; i++) _settleWeight(members[i]);
    }

    function _decayed(address who) internal view returns (uint256 w) {
        w = weight[who];
        if (lastSet[who] == 0 || halfLife == 0) return w;
        uint256 el = block.timestamp - lastSet[who];
        uint256 factor = el / halfLife;          // 经过多少个半衰期
        if (factor == 0) return w;
        if (factor > 63) factor = 63;
        w = w >> factor;                         // 指数折半：w * (1/2)^factor
    }

    function _settleWeight(address who) internal {
        uint256 oldW = weight[who];
        uint256 newW = _decayed(who);
        if (newW != oldW) {
            totalWeight = totalWeight - oldW + newW;
            weight[who] = newW;
        }
        lastSet[who] = block.timestamp;
        // 结算旧权重期间的累计
        uint256 earned = oldW * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (earned > owed) pending[who] += earned - owed;
        debt[who] = newW * accPerShare / 1e18;
    }

    function claimable(address who) public view returns (uint256) {
        uint256 s = _decayed(who);
        uint256 base = pending[who];
        uint256 extra = s * accPerShare / 1e18;
        uint256 owed = debt[who];
        if (extra > owed) base += extra - owed;
        return base;
    }

    function claim() external {
        _settleWeight(msg.sender);
        uint256 amt = pending[msg.sender];
        require(amt > 0, "none");
        pending[msg.sender] = 0;
        totalClaimed[msg.sender] += amt;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Claimed(msg.sender, amt);
    }

    receive() external payable {}
}
