// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {ThreePeaksMod} from "../kit/mod_threePeaks.sol";
import {CommunityChestMod} from "../kit/mod_communityChest.sol";
import {PerfectTenMod} from "../kit/mod_perfectTen.sol";
import {DoubleRainbowMod} from "../kit/mod_doubleRainbow.sol";

contract MockPriceToken15 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods15Test is Test {
    MockPriceToken15 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);
    address dave = address(0xD0D);
    address vault = address(0xCAFE);

    function setUp() public {
        tk = new MockPriceToken15(6250000000);
        token = address(tk);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }
    function buy(address m, address who, uint256 toks, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, toks, paid)); require(ok);
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_threePeaks() public {
        address m = proxy(address(new ThreePeaksMod()), "");
        tk.setPrice(12500000000);   // 2 倍
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "peak 2x");
    }

    function test_communityChest() public {
        address m = proxy(address(new CommunityChestMod()), abi.encode(vault));
        tax(m, 0.5 ether);
        uint256 before = vault.balance;
        grad(m);
        assertEq(vault.balance - before, 0.5 ether, "vault gets all");
    }

    function test_perfectTen() public {
        address m = proxy(address(new PerfectTenMod()), "");
        tax(m, 1 ether);
        for (uint256 i = 0; i < 9; i++) buy(m, alice, 1, 0);
        uint256 before = bob.balance;
        buy(m, bob, 1, 0);   // 第 10 笔 → 小奖 0.1
        assertEq(bob.balance - before, 0.1 ether, "small 10%");
    }

    function test_doubleRainbow() public {
        address m = proxy(address(new DoubleRainbowMod()), "");
        buy(m, alice, 1, 0);
        buy(m, bob, 1, 0);
        buy(m, carol, 1, 0);
        buy(m, dave, 1, 0);
        tax(m, 1 ether);
        uint256 a0 = alice.balance;
        uint256 d0 = dave.balance;
        grad(m);
        assertEq(alice.balance - a0, 0.2 ether, "early 20% each");
        assertEq(dave.balance - d0, uint256(0.4 ether) / 3, "late share");
    }
}
