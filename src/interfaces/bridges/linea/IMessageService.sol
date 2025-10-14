// SPDX-License-Identifier: BUSL-1.1
pragma solidity >=0.8.0;

interface IMessageService {
    function claimMessage(
        address from,
        address to,
        uint256 fee,
        uint256 value,
        address payable feeRecipient,
        bytes calldata callData,
        uint256 nonce
    )
        external;

    /**
     * @notice Sends a message for transporting from the given chain.
     * @dev This function should be called with a msg.value = _value + _fee. The fee will be paid on the destination
     * chain.
     * @param _to The destination address on the destination chain.
     * @param _fee The message service fee on the origin chain.
     * @param _calldata The calldata used by the destination message service to call the destination contract.
     */
    function sendMessage(address _to, uint256 _fee, bytes calldata _calldata) external payable;

    function sender() external view returns (address);
    function nextMessageNumber() external view returns (uint256);
}
