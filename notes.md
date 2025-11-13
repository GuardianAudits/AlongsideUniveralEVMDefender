What we need to do:

Before swap: 
- We get the oracle report
- We check the direction of the swap, whether it's buy or sell and liquidity is allocated accordingly.

Challenges:
- Transient storage stuff, why we need it, no mappings, etc.
- Clamping oracle, we need to clamp both ranges and liquidity, challenge with clamping liquidity
- Tick spacing: sacrificing precision vs gas