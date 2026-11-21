// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 月度返税：按交易量记账，每个周期结束后按份额返还税池
contract TaxRebateMod is IModule {
    address public token;
    bool public initialized;
    uint256 public period;
    uint256 public periodStart;
    mapping(address => uint256) public volume;
    uint256 public totalVolume;
    uint256 public pot;
    bool public settled;
    mapping(address => uint256) public claimed;

    event Rebate(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 days_ = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        period = (days_ == 0 ? 30 : days_) * 1 days;
        periodStart = block.timestamp;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken { _add(buyer, paid); }
    function onSell(address seller, uint256, uint256 received) external override onlyToken { _add(seller, received); }

    function _add(address who, uint256 amt) internal {
        if (amt == 0) return;
        volume[who] += amt;
        totalVolume += amt;
    }

    function onGraduated(address, uint256) external override onlyToken {
        if (block.timestamp >= periodStart + period) settled = true;
    }

    function claimable(address who) public view returns (uint256) {
        if (!settled || totalVolume == 0 || volume[who] == 0) return 0;
        uint256 due = pot * volume[who] / totalVolume;
        return due > claimed[who] ? due - claimed[who] : 0;
    }

    function claim() external {
        uint256 amt = claimable(msg.sender);
        require(amt > 0, "none");
        claimed[msg.sender] += amt;      // 累计记账，不清 pot/totalVolume，人人可领
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok, "pay");
        emit Rebate(msg.sender, amt);
    }

    receive() external payable {}
}
