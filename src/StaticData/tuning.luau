-- Native server configuration key names recovered from libraftpirates.so.
-- Actual historical values were not supplied. Eight preserves the existing
-- private-server dice cap, and repair/salvage rates are deliberately absent.
return {
    -- Server-side pacing for the revival. Historical damage multiplier unknown.
    BATTLE_DAMAGE_PER_PIP = 30,
    BATTLE_MAX_ATTACK_DICE = 8,
    BATTLE_MAX_DEFEND_DICE = 8,
}
