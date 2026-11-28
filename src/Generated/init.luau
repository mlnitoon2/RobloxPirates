local masks = script:FindFirstChild('alphaMasks')
return {alphaMasks=masks and require(masks) or nil,atlases=require(script.atlases),images=require(script.images),menus=require(script.menus),templates=require(script.templates),animations=require(script.animations),fonts=require(script.fonts),localization=require(script.localization)}
