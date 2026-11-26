// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {ChainJackpotMod} from "../kit/mod_chainJackpot.sol";
import {WhaleAlertMod} from "../kit/mod_whaleAlert.sol";
import {LoyalHolderMod} from "../kit/mod_loyalHolder.sol";
import {AntiPaperHandMod} from "../kit/mod_antiPaperHand.sol";
import {BelowIssueMod} from "../kit/mod_belowIssue.sol";
import {AnniversaryEggMod} from "../kit/mod_anniversaryEgg.sol";

contract MockPriceToken4 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods4Test is Test {
    MockPriceToken4 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken4(6250000000);
        token = address(tk);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }

    function call(address m, string memory sig) internal returns (bool) {
        (bool ok,) = m.call(abi.encodeWithSignature(sig));
        return ok;
    }
    function call2(address m, string memory sig, address a, uint256 x, uint256 y) internal returns (bool) {
        (bool ok,) = m.call(abi.encodeWithSignature(sig, a, x, y));
        return ok;
    }

    function test_chainJackpot() public {
        address m = proxy(address(new ChainJackpotMod()), abi.encode(uint256(3)));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0)); // 连买 3 次
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "chain jackpot");
    }

    function test_whaleAlert() public {
        address m = proxy(address(new WhaleAlertMod()), abi.encode(uint256(0.5 ether)));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0.5 ether)); // ≥0.5
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.06 ether, "whale refund");
    }

    function test_loyalHolder() public {
        address m = proxy(address(new LoyalHolderMod()), abi.encode(uint256(1)));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", bob, 100, 0));
        vm.prank(token);
        require(call2(m, "onSell(address,uint256,uint256)", bob, 50, 0)); // bob 卖过
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok2);
        vm.warp(block.timestamp + 1 days + 1);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool _og,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(_og);
        assertEq(alice.balance - before, 0.4 ether, "only loyal alice gets all");
    }

    function test_antiPaperHand() public {
        address m = proxy(address(new AntiPaperHandMod()), "");
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", bob, 300, 0));
        vm.prank(token);
        require(call2(m, "onSell(address,uint256,uint256)", bob, 300, 0)); // bob 纸手
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok2);
        vm.prank(token);
        (bool _og,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(_og);
        uint256 before = alice.balance;
        vm.prank(alice);
        require(call(m, "claim()"));
        assertEq(alice.balance - before, 0.4 ether, "loyal gets all");
    }

    function test_belowIssue() public {
        address m = proxy(address(new BelowIssueMod()), "");
        tk.setPrice(5000000000);   // 低于发行价 6.25e9
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "below issue refund");
    }

    function test_anniversaryEgg() public {
        address m = proxy(address(new AnniversaryEggMod()), abi.encode(uint256(365)));
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", alice, 100, 0));
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.3 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.3 ether))); require(ok2);
        vm.warp(block.timestamp + 366 days);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        vm.prank(token);
        require(call2(m, "onBuy(address,uint256,uint256)", bob, 100, 0)); // 周年触发
        assertEq((alice.balance - a0) + (bob.balance - b0), 0.3 ether, "egg to a buyer");
    }
}
