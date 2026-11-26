// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {CurveTokenV5} from "../LaunchpadV18.sol";

/// 测试辅助：部署一份实现合约，然后按 EIP-1167 克隆并初始化
abstract contract CloneHelper {
    CurveTokenV5 internal impl;

    function _ensureImpl() internal {
        if (address(impl) == address(0)) impl = new CurveTokenV5();
    }

    function _clone(
        string memory n, string memory s, string memory m,
        address cr, address pf, address q,
        CurveTokenV5.Cfg memory cfg
    ) internal returns (CurveTokenV5 t) {
        _ensureImpl();
        bytes memory init = abi.encodePacked(
            hex"3d602d80600a3d3981f3",
            hex"363d3d373d3d3d363d73",
            address(impl),
            hex"5af43d82803e903d91602b57fd5bf3"
        );
        address a;
        assembly { a := create(0, add(init, 0x20), mload(init)) }
        require(a != address(0), "clone failed");
        t = CurveTokenV5(payable(a));
        t.initialize(n, s, m, cr, pf, q, cfg);
    }
}
