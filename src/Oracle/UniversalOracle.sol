// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Ownable2Step, Ownable} from "openzeppelin-contracts/access/Ownable2Step.sol";
import {AggregatorV2V3Interface} from "chainlink/shared/interfaces/AggregatorV2V3Interface.sol";
import {Initializable} from "openzeppelin-contracts/proxy/utils/Initializable.sol";
contract UniversalOracle is Ownable2Step, Initializable {
    error ArrayLengthMismatch();
    error GracePeriodNotOver();
    error InvalidFeedData();
    error InvalidFeedType();
    error FeedNotSet();
    error SequencerDown();
    error ZeroAddress();

    enum FeedType {
        Unset,
        Manual,
        Chainlink
}

    struct Feed {
        FeedType feedType;
        bytes31 oracleData;
    }

    uint256 internal constant GRACE_PERIOD_TIME = 3600;

    AggregatorV2V3Interface internal sequencerUptimeFeed;

    mapping(address => Feed) public feeds;

    constructor(address multisig) Ownable(multisig) {}

    function initialize(address _sequencerUptimeFeed, address[] memory assets, Feed[] memory _feeds) external initializer {
        if (_sequencerUptimeFeed == address(0)) revert ZeroAddress();

        sequencerUptimeFeed = AggregatorV2V3Interface(_sequencerUptimeFeed);

        if (assets.length != 0) {
            _setFeeds(assets, _feeds);
        }
    }

    function getLatestPrice(address asset) external view returns (uint256) {
        Feed memory oracle = feeds[asset];

        if (oracle.feedType == FeedType.Chainlink) {
            _checkSequencer();

            AggregatorV2V3Interface priceFeed = AggregatorV2V3Interface(address(bytes20(bytes31(oracle.oracleData))));
            (, int256 price,,,) = priceFeed.latestRoundData();

            uint256 decimals = priceFeed.decimals();
            return uint256(price) * (10 ** (18 - decimals));
        }

        if (oracle.feedType == FeedType.Manual) {
            return uint256(uint248(bytes31(oracle.oracleData)));
        }

        revert FeedNotSet();
    }

    function setFeeds(address[] memory assets, Feed[] memory _feeds) external onlyOwner {
        _setFeeds(assets, _feeds);
    }

    function setFeed(address asset, FeedType feedType, bytes31 feedData) external onlyOwner {
        _setFeed(asset, feedType, feedData);
    }

    function getFeed(address asset) external view returns (uint8 feedType, bytes31 oracleData){
        Feed memory feed = feeds[asset];
        return (uint8(feed.feedType), feed.oracleData);
    }

    function _setFeeds(address[] memory assets, Feed[] memory _feeds) internal {
        uint256 length = assets.length;
        if (length != _feeds.length) revert ArrayLengthMismatch();

        for (uint256 i; i < length; i++) {
            _setFeed(assets[i], _feeds[i].feedType, _feeds[i].oracleData);
        }
    }

    function _setFeed(address asset, FeedType feedType, bytes31 feedData) internal {
        if (asset == address(0)) revert ZeroAddress();
        if (feedData == bytes31(0)) revert InvalidFeedData();

        feeds[asset] = Feed(feedType, feedData);
    }

    function _checkSequencer() internal view {
        (
            /*uint80 roundID*/
            ,
            int256 answer,
            uint256 startedAt,
            /*uint256 updatedAt*/
            ,
            /*uint80 answeredInRound*/
        ) = sequencerUptimeFeed.latestRoundData();

        // Answer == 0: Sequencer is up
        // Answer == 1: Sequencer is down
        bool isSequencerUp = answer == 0;
        if (!isSequencerUp) {
            revert SequencerDown();
        }

        // Make sure the grace period has passed after the
        // sequencer is back up.
        uint256 timeSinceUp = block.timestamp - startedAt;
        if (timeSinceUp <= GRACE_PERIOD_TIME) {
            revert GracePeriodNotOver();
        }
    }
}
