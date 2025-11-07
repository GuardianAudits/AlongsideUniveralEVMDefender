interface IMerchantController {
    function mint(address uAsset, address to, uint256 amount) external;
    function burn(address uAsset, address from, uint256 amount) external;
    function assetsWhitelist(address asset) external view returns (bool);
}
