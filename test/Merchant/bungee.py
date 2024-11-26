import requests
import argparse
import os
API_KEY = os.environ["BUNGEE_API_KEY"]

def get_bungee_quote(
    from_chain_id,
    from_token_address,
    to_chain_id,
    to_token_address,
    from_amount,
    user_address,
    recipient
):
    """
    Get a quote from Bungee's API for token bridging
    Returns the first route from the response
    """
    url = "https://api.socket.tech/v2/quote"


    payload = {
        "fromChainId": from_chain_id,
        "fromTokenAddress": from_token_address,
        "toChainId": to_chain_id,
        "toTokenAddress": to_token_address,
        "fromAmount": from_amount,
        "userAddress": user_address,
        "uniqueRoutesPerBridge": "true",
        "includeBridges": "across",
        "sort": "time",
        "singleTxOnly": "true",
        "isContractCall": "true",
        "recipient": recipient
    }

    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "API-KEY": API_KEY
    }

    response = requests.get(url, params=payload, headers=headers)
    data = response.json()

    # Return the first route if available, otherwise return None
    if data["result"]["routes"]:
        return data["result"]["routes"][0]
    else:
        return None

def get_single_tx_calldata(route):
    """
    Build a single transaction from a Bungee route
    Returns the txData from the response
    """
    url = "https://api.socket.tech/v2/build-tx"
    
    payload = {
        "route": route
    }
    
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "API-KEY": API_KEY
    }

    response = requests.post(url, json=payload, headers=headers)
    data = response.json()
    
    # # Navigate through the nested structure to get txData
    return data["result"]["txData"]

"""
Example:
python bungee.py \
    --from-chain-id 8453 \
    --from-token-address 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913 \
    --to-chain-id 1 \
    --to-token-address 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 \
    --from-amount 50000000000 \
    --user-address 0xA4AD4f68d0b91CFD19687c881e50f3A00242828c \
    --recipient 0x13B7e84Df27982fc3491A0dFdef0E5CBa6F1480c
"""

def main():
    parser = argparse.ArgumentParser(description='Get Bungee bridge quote')
    
    parser.add_argument('--from-chain-id', required=True, help='Source chain ID')
    parser.add_argument('--from-token-address', required=True, help='Source token address')
    parser.add_argument('--to-chain-id', required=True, help='Destination chain ID')
    parser.add_argument('--to-token-address', required=True, help='Destination token address')
    parser.add_argument('--from-amount', required=True, help='Amount to bridge')
    parser.add_argument('--user-address', required=True, help='User wallet address')
    parser.add_argument('--recipient', required=True, help='Recipient address')

    args = parser.parse_args()

    route = get_bungee_quote(
        args.from_chain_id,
        args.from_token_address,
        args.to_chain_id,
        args.to_token_address,
        args.from_amount,
        args.user_address,
        args.recipient
    )

    if route is None:
        raise Exception("No route found")

    calldata = get_single_tx_calldata(route)
    print(calldata)

if __name__ == "__main__":
    main()

