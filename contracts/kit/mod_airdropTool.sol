// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 早期支持者空投：毕业时税池均分给最早买入的前 N 名买家
contract AirdropToolMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxN;
    address[] public early;
    mapping(address => bool) public joined;
    uint256 public pot;
    bool public paidOut;

    event Airdrop(uint256 perUser, uint256 count);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        maxN = n == 0 || n > 100 ? 100 : n;   // 钳位 ≤100：毕业逐个转账在 3M gas 内可控
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (early.length < maxN && !joined[buyer]) {
            joined[buyer] = true;
            early.push(buyer);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || early.length == 0) return;
        paidOut = true;
        uint256 per = pot / early.length;
        pot = 0;
        for (uint256 i = 0; i < early.length; i++) {
            (bool ok,) = early[i].call{value: per}("");
            if (!ok) pot += per;
        }
        emit Airdrop(per, early.length);
    }

    receive() external payable {}
}
