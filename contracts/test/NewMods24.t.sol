// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PrimeBlockMod} from "../kit/mod_primeBlock.sol";
import {HashPairMod} from "../kit/mod_hashPair.sol";
import {BlockSumMod} from "../kit/mod_blockSum.sol";
import {PriceTailMod} from "../kit/mod_priceTail.sol";
import {VolumePulseMod} from "../kit/mod_volumePulse.sol";
import {MinutePairMod} from "../kit/mod_minutePair.sol";

contract MockPriceToken24 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods24Test is Test {
    MockPriceToken24 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken24(6250000007);   // 末位 7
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

    function test_primeBlock() public {
        address m = proxy(address(new PrimeBlockMod()), "");
        // 找一个末 5 位是质数的块号：100003 是质数 → vm.roll(100003)
        vm.roll(100003);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "prime block");
    }

    function test_hashPair() public {
        address m = proxy(address(new HashPairMod()), "");
        // 扫描找一个末两位相同的块
        bool hit = false;
        for (uint256 b = 1; b < 60; b++) {
            vm.roll(b);
            uint256 h = uint256(keccak256(abi.encodePacked(alice, block.number)));
            if (h % 10 == (h / 10) % 10) { buy(m, alice, 100, 0); hit = true; break; }
        }
        require(hit, "no pair block");
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "hash pair");
    }

    function test_blockSum() public {
        address m = proxy(address(new BlockSumMod()), abi.encode(uint256(7)));
        vm.roll(1024);   // 1+0+2+4 = 7
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block sum");
    }

    function test_priceTail() public {
        address m = proxy(address(new PriceTailMod()), abi.encode(uint256(7)));
        buy(m, alice, 100, 0);   // price 末位 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price tail");
    }

    function test_volumePulse() public {
        address m = proxy(address(new VolumePulseMod()), abi.encode(uint256(1 ether)));
        buy(m, alice, 1, 0.4 ether);
        buy(m, alice, 1, 0.7 ether);   // 累计 1.1 ≥ 1
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "volume pulse");
    }

    function test_minutePair() public {
        address m = proxy(address(new MinutePairMod()), "");
        vm.warp(11 * 60 + 11 * 3600);   // 11:11
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "minute pair");
    }
}
