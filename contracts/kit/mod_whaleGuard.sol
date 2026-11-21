// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 鲸鱼护栏：单笔 ≥ X 的鲸鱼买入后，下一笔小额买入的散户拿走税池
contract WhaleGuardMod is IModule {
    address public token;
    bool public initialized;
    uint256 public whaleWei;
    uint256 public smallWei;
    bool public armed;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Guard(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 w, uint256 s) = abi.decode(data, (uint256, uint256));
            whaleWei = w == 0 ? 1 ether : w;
            smallWei = s == 0 ? 0.01 ether : s;
        } else {
            whaleWei = 1 ether;
            smallWei = 0.01 ether;
        }
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 铁律：单次最多发税池 30%
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Guard(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (armed && paid <= smallWei) { pendingWinner = buyer; armed = false; }
        if (paid >= whaleWei) armed = true;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
