// SPDX-License-Identifier: MIT
pragma solidity 0.8.29;

contract Multicall {
    struct Call {
        address target;
        bytes callData;
    }

    function aggregate(Call[] calldata calls) public returns (bytes[] memory returnData) {
        returnData = new bytes[](calls.length);
        for (uint256 i; i < calls.length; ++i) {
            (bool success, bytes memory data) = calls[i].target.call(calls[i].callData);
            if (!success) {
                assembly {
                    revert(add(data, 0x20), mload(data))
                }
            }
            returnData[i] = data;
        }
    }
}
