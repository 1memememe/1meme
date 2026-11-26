// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";

contract KernelV2Impl is KernelV2 {
    constructor(string memory n, string memory s, string memory mt, address cr, address pf, address rt, KernelV2.P memory p, ModReq[] memory reqs)
        KernelV2(n, s, mt, cr, pf, rt, p, reqs) {}
}
import {LaunchpadV20} from "../kit/LaunchpadV20.sol";
import {KernelV2, ModReq} from "../kit/KernelV2.sol";
import {HolderRankMod} from "../kit/mod_holderRank.sol";
import {DividendMod} from "../kit/mod_dividend.sol";

contract KernelV2Test is Test {
    LaunchpadV20 factory;
    address alice = address(0xA11CE);
    uint256 constant SALT = 1;

    function setUp() public {
        vm.deal(alice, 100 ether);
        vm.deal(address(this), 10 ether);
        factory = new LaunchpadV20(alice);
        vm.prank(alice);
        factory.approveCode(keccak256(type(KernelV2Impl).creationCode), true);
    }

    function deployToken(ModReq[] memory reqs) internal returns (address) {
        KernelV2.P memory p;
        p.buyTaxBps = 100; p.sellTaxBps = 100; p.vestBps = 10000;
        p.gradTarget = 15 ether;
        address[] memory rec = new address[](1); rec[0] = address(this);
        p.recips = rec;
        uint16[] memory sh = new uint16[](1); sh[0] = 10000;
        p.shares = sh;
        bytes memory code = type(KernelV2Impl).creationCode;
        bytes memory args = abi.encode("T","T","{}",address(this),address(this),address(0),p,reqs);
        return factory.deploy{value: 0.001 ether}(code, args, bytes32(SALT));
    }

    function test_registeredModulesWork() public {
        // 注册模块实现（已转注册表模式：无参 init）
        address rank = address(new HolderRankMod());
        address div  = address(new DividendMod());
        vm.prank(alice);
        factory.registerImpl(rank, true);
        vm.prank(alice);
        factory.registerImpl(div, true);
        ModReq[] memory reqs = new ModReq[](2);
        reqs[0] = ModReq(rank, "");
        reqs[1] = ModReq(div, "");
        address token = deployToken(reqs);
        address p1 = KernelV2(payable(token)).modules(0);
        address p2 = KernelV2(payable(token)).modules(1);
        assertTrue(p1 != address(0) && p2 != address(0), "proxies created");
        assertTrue(factory.isProxy(p1), "proxy1 registered");
        assertEq(HolderRankMod(payable(p1)).token(), token, "proxy bound to token");
        assertEq(DividendMod(payable(p2)).token(), token, "div proxy bound");
    }

    function test_unregisteredModuleReverts() public {
        // 直接构造内核（绕过工厂）验证 module 校验
        address evil = address(new HolderRankMod());
        KernelV2.P memory p;
        p.buyTaxBps = 100; p.sellTaxBps = 100; p.vestBps = 10000; p.gradTarget = 15 ether;
        address[] memory rec = new address[](1); rec[0] = address(this);
        p.recips = rec;
        uint16[] memory sh = new uint16[](1); sh[0] = 10000;
        p.shares = sh;
        ModReq[] memory reqs = new ModReq[](1);
        reqs[0] = ModReq(evil, "");
        vm.expectRevert();
        new KernelV2Impl("T","T","{}",address(this),address(this),address(0),p,reqs);
    }

    function test_onlyPlatformCanRegister() public {
        address m = address(new HolderRankMod());
        vm.prank(address(0xB0B));
        vm.expectRevert(bytes("auth"));
        factory.registerImpl(m, true);
    }
}
