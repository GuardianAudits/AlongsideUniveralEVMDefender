interface IMerchantController {
    function mint(address uAsset, address to, uint256 amount) external;
    function burn(address uAsset, address from, uint256 amount) external;
    function isAssetWhitelisted(address asset) external view returns (bool);
}
