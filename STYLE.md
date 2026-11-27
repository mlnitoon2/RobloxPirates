# Roblox source conventions

- Spell out Roblox service bindings (ReplicatedStorage, ServerScriptService, UserInputService).
- PascalCase for services, modules and classes; camelCase for locals and functions; LOUD_SNAKE_CASE for constants.
- Separate services, requires and logical sections with blank lines. Preserve protocol field names and public compatibility API names.
- ServerScriptService contains authorization, validation and persistence. PlayerState is the data authority; client reads Replica and sends intents.
- StyLua formats Luau, clang-format formats C++. The Roblox style checker also normalizes existing service aliases and spacing; it is not a full semantic linter.

Run `py tools/roblox_style.py --fix` then `stylua --syntax Luau src/Pirates src/Server src/client.client.luau src/server.server.luau vendor/Hydra tests`. The formatting workflow does both and commits the result; validation checks service bindings.

References: https://create.roblox.com/docs/luau/variables ; https://create.roblox.com/docs/scripting/security/client-server-boundary ; https://playerstate.netlify.app/best-practices
