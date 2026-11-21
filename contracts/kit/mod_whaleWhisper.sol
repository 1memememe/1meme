// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 鲸语：毕业时税池发给最后一位大户（单笔 ≥ X BNB）买家
contract WhaleWhisperMod is IModule {
    address public token;
    bool public initialized;
    uint256 public minWei;
    address public lastWhale;
    uint256 public pot;
    bool public paidOut;

    event Whisper(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 m = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        minWei = m == 0 ? 0.5 ether : m;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid >= minWei) lastWhale = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}

    function onGraduated(address, uint256) external override onlyToken {
        if (paidOut || lastWhale == address(0)) return;
        paidOut = true;
        uint256 amt = pot; pot = 0;
        (bool ok,) = lastWhale.call{value: amt}("");
        if (!ok) pot = amt;
        emit Whisper(lastWhale, amt);
    }

    receive() external payable {}
}
