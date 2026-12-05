# THE LAST TRAIN — Master Development Brief

You are continuing an existing Godot 4 project, not creating a mockup or replacing it with a short demo. Preserve the title, seven-chapter mystery, 22 memory discoveries, three endings, atmospheric visual identity, and the current save/story systems unless a verified bug requires a change.

## Non-negotiable delivery rules
1. Inspect the entire project before editing. Do not overwrite existing work blindly.
2. Make changes in the actual project files and scenes. A prompt, plan, screenshot, or generated concept image is not implementation.
3. Create original, consistent 3D characters with distinct silhouettes, faces, layered clothing, accessories, materials, rig/pivot structure, and animation states. Do not describe primitive placeholders as sculpted AAA assets. If using procedural meshes, improve their silhouette and detail and clearly document the technique.
4. Create cohesive, navigable 3D environments for all seven chapters: platform zero, carriage of names, moving forest, drowned station, clockwork city, last passenger/mirror corridor, and the terminus. Use deliberate composition, readable paths, layered set dressing, lighting, fog, material variation, and chapter-specific landmarks.
5. Implement a playable loop: movement, camera, interaction, discoveries, story progression, save/load, ending selection, menu, and touch controls. Do not leave visible controls that do nothing.
6. For co-op, implement host/join, connection failure handling, player replication, and synchronized discoveries. Test over at least two clients before claiming multiplayer works. If network restrictions prevent testing, state that explicitly.
7. Use Godot 4 APIs and parse/import the project with the Godot executable. Then launch the game and test movement, camera, collision, interaction, chapter progression, save/load, menus, mobile controls, and multiplayer where possible. Static text checks alone are not a runtime test.
8. Track every asset in `docs/ASSET_REGISTER.csv`, including whether it is original, procedural, externally sourced, and its license/provenance.
9. Fix errors found during validation rather than merely listing them. Re-run tests after fixes.
10. Never claim completion based on file presence. Report implementation, tests actually executed, failures, and any remaining unverified items honestly.

## Visual direction
A lonely night train outside time. Deep navy and blue-violet shadows, low-lying fog, controlled amber practical lights, reflective wet stone, worn steel and enamel, subtle emissive signals, deep negative space, large distant silhouettes, and distinctive chapter color accents. Avoid bright generic fantasy colors, flat greybox layouts, cluttered UI, stock asset mixing, and repetitive identical rooms.

## Character requirements
- Human proportions and readable face: hair silhouette, brow, eyes, nose, mouth, ears, neck, hands, boots.
- Distinct layered clothing: coat, lapels, scarf, belt, buckle, satchel/straps, seams and small metallic details.
- Character-specific palettes/accessories, not simple recolors alone.
- Locomotion: idle/breathing, walk, run, start/stop transitions, limb swing, body weight shift; interaction reaction and any story-specific animation that the game supports.
- Remote players must animate from replicated movement, not remain static.
- Check collision height, camera framing, ground contact, clipping, shadows, and readability in the actual game camera.

## Environment requirements
- Each chapter should have an identifiable landmark and unique material/light treatment.
- Use modular set pieces, custom/procedural materials and normal maps, environmental storytelling, silhouettes, interactable props and clear navigation.
- Keep performance in mind for low-end PCs and mobile: reuse materials, limit shadow-casting lights, avoid excessive transparent surfaces, and profile actual scenes.

## Final deliverables
Return exactly the useful artifacts requested by the user: (1) the editable full project ZIP, (2) this master brief, and (3) the run/verification guide. Ensure all three are current and the project ZIP contains the same source as the standalone documents. Include actual test logs and screenshots only if they were produced during real runs. Do not claim an APK/AAB or tested online session unless built/tested successfully.
