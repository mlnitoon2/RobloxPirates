# Native configuration recovery — Pass 16

Direct inspection of the supplied ARMv7 libraftpirates.so:

- getMaxTotalDice(int), 0x36d7e8: reads BATTLE_MAX_ATTACK_DICE when argument is 1, otherwise BATTLE_MAX_DEFEND_DICE. The original XML additionally limits by available BP divided by 2 and eight dice sprites.
- getResourcesRequiredToRepair, 0x377e50: visits BlueprintInfo material slots 4 through 1 (offsets 0x44 down to 0x2c), multiplying recipe quantities by REPAIR_RATE_%i / 100 with integer truncation. Positive quantities are aggregated. Native material ID 9 uses REPAIR_RATE_RAFT.
- getResourcesForSalvageFromGridObjectId, 0x37572c: analogous RECOVER_RATE_%i and RECOVER_RATE_RAFT calculation.
- MaterialAllowForRepair, 0x36bc68, returns true in this binary.
- Native rate indexes advance over nonempty eligible recipe slots; duplicate material quantities are accumulated.

The historical configuration values are missing. The included tuning module retains the private-server eight-dice cap. NativeEconomy implements the recovered per-blueprint quote arithmetic and is tested with synthetic values, but is deliberately not connected to actual debits/refunds until authentic configuration and material mapping are established. The private server labels raft parts as material 10 rather than native 9.

The English stance popup asks whether to retaliate when the opponent retreats. Automatic role reversal after every ordinary round has therefore been removed. The swap protocol implementation remains available, but the exact original server retreat/retaliation sequence is still unknown.
