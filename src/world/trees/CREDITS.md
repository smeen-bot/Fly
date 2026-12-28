# Trees

The trees and their textures are our own, grown by `tools/models/trees.gd`.

How they are drawn far away (octahedral impostors) comes from PelvisBass' Godot-Experiments,
https://github.com/PelvisBass/Godot-Experiments, commit a624a14, licence MIT (`LICENSE.txt`):

- here: `tree_picture.gd`, `tree_views.gdshaderinc`, `tree_near.gdshader`, `tree_far.gdshader`, `tree_shadow.gdshader`
- in `tools/models/`: `tree_baker.gd`, `tree_bake.gdshader`, `tree_bake.glsl`

Changed: renamed; wind, debug views and unused options removed; distances measured in 3D from the viewer; light through
leaves no longer green; the targeting pod sees no colour in them; views meet at the trunk instead of by parallax; the
picture is whole before the mesh goes; the baker tests depth. `forest.gd` is our own.
