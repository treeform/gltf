import
  std/[base64, json, os],
  gltf,
  pixie,
  vmath,
  test_accessor_bounds,
  test_vertex_references,
  test_meshopt,
  test_mesh_quantization,
  test_tangents,
  test_morphs,
  test_material_animation,
  test_texture_animation,
  test_vertex_colors,
  test_ibl_materials,
  test_transmission,
  test_diffuse_transmission,
  test_punctual_lights,
  test_emissive_strength,
  test_anisotropy,
  test_clearcoat,
  test_iridescence,
  test_specular,
  test_specular_glossiness,
  test_sheen,
  test_unlit,
  test_texture_images
import test_shader_layout
import test_texture_mips

proc writeBytes(path: string, bytes: openArray[byte]) =
  ## Writes raw bytes to a test fixture file.
  var data = newString(bytes.len)
  for i, value in bytes:
    data[i] = char(value)
  writeFile(path, data)

echo "Testing empty glTF file."
let gltfFile = GltfFile(
  path: "demo.glb",
  root: Node()
)
doAssert gltfFile.path == "demo.glb"
doAssert gltfFile.root != nil

echo "Testing skeleton files without meshes or buffers."
let rigOnly = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "nodes": [
      {"name": "Hips", "children": [1]},
      {"name": "Head", "translation": [0, 2, 0]}
    ],
    "scenes": [{"nodes": [0]}],
    "scene": 0
  },
  "",
  @[]
)
doAssert rigOnly.walkNodes().len == 3
for node in rigOnly.walkNodes():
  doAssert node.mesh == nil
  if node.name == "Head":
    doAssert node.pos == vec3(0, 2, 0)

echo "Testing bounding sphere defaults."
let bounds = gltfFile.root.getBoundingSphere()
doAssert bounds.radius == 0

echo "Testing node tree walking."
let nodes = gltfFile.root.walkNodes()
doAssert nodes.len == 1

echo "Testing node matrix transforms."
let expectedMatrix = mat4(
  1.0, 0.0, 0.0, 0.0,
  0.0, 0.0, -1.0, 0.0,
  0.0, 1.0, 0.0, 0.0,
  1.5, 2.5, 3.5, 1.0
)
let model = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "buffers": [],
    "bufferViews": [],
    "accessors": [],
    "images": [],
    "textures": [],
    "samplers": [],
    "materials": [],
    "meshes": [],
    "nodes": [
      {
        "name": "MatrixNode",
        "matrix": [
          1.0, 0.0, 0.0, 0.0,
          0.0, 0.0, -1.0, 0.0,
          0.0, 1.0, 0.0, 0.0,
          1.5, 2.5, 3.5, 1.0
        ]
      }
    ],
    "scenes": [{"nodes": [0]}],
    "scene": 0,
    "animations": []
  },
  ".",
  @[]
)
let matrixNode = model["MatrixNode"]
doAssert matrixNode != nil
doAssert matrixNode.pos == vec3(1.5, 2.5, 3.5)
doAssert matrixNode.trs ~= expectedMatrix

echo "Testing quaternion and matrix transform agreement."
let quarterTurn = sqrt(0.5'f32)
let quatVsMatrixModel = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "buffers": [],
    "bufferViews": [],
    "accessors": [],
    "images": [],
    "textures": [],
    "samplers": [],
    "materials": [],
    "meshes": [],
    "nodes": [
      {
        "name": "QuatNode",
        "rotation": [0.0, quarterTurn, 0.0, quarterTurn]
      },
      {
        "name": "MatrixNodeY",
        "matrix": [
          0.0, 0.0, -1.0, 0.0,
          0.0, 1.0, 0.0, 0.0,
          1.0, 0.0, 0.0, 0.0,
          0.0, 0.0, 0.0, 1.0
        ]
      }
    ],
    "scenes": [{"nodes": [0, 1]}],
    "scene": 0,
    "animations": []
  },
  ".",
  @[]
)
let
  quatNode = quatVsMatrixModel["QuatNode"]
  matrixNodeY = quatVsMatrixModel["MatrixNodeY"]
  xAxis = vec3(1, 0, 0)
doAssert quatNode != nil
doAssert matrixNodeY != nil
doAssert quatNode.trs ~= matrixNodeY.trs
doAssert quatNode.trs * xAxis ~= vec3(0, 0, -1)
doAssert matrixNodeY.trs * xAxis ~= vec3(0, 0, -1)

echo "Testing KHR_node_visibility."
let visibilityBuffer =
  "\0\0\0\0" &
  "\0\0\x80\x3f" &
  "\x01\x00"
let visibilityModel = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "extensionsRequired": ["KHR_node_visibility"],
    "extensionsUsed": ["KHR_node_visibility", "KHR_animation_pointer"],
    "buffers": [
      {
        "byteLength": 10
      }
    ],
    "bufferViews": [
      {"buffer": 0, "byteOffset": 0, "byteLength": 8},
      {"buffer": 0, "byteOffset": 8, "byteLength": 2}
    ],
    "accessors": [
      {"bufferView": 0, "componentType": 5126, "count": 2, "type": "SCALAR"},
      {"bufferView": 1, "componentType": 5121, "count": 2, "type": "SCALAR"}
    ],
    "images": [],
    "textures": [],
    "samplers": [],
    "materials": [],
    "meshes": [],
    "nodes": [
      {"name": "RootVisibility", "children": [1, 2]},
      {
        "name": "InvisibleNode",
        "extensions": {"KHR_node_visibility": {"visible": false}}
      },
      {
        "name": "AnimatedNode",
        "extensions": {"KHR_node_visibility": {"visible": true}}
      }
    ],
    "animations": [
      {
        "channels": [
          {
            "sampler": 0,
            "target": {
              "extensions": {
                "KHR_animation_pointer": {
                  "pointer": "/nodes/2/extensions/KHR_node_visibility/visible"
                }
              }
            }
          }
        ],
        "samplers": [
          {"input": 0, "output": 1, "interpolation": "STEP"}
        ]
      }
    ],
    "scenes": [{"nodes": [0]}],
    "scene": 0
  },
  ".",
  @[visibilityBuffer]
)
var invisibleNode, animatedNode: Node
for node in visibilityModel.walkNodes():
  if node.name == "InvisibleNode":
    invisibleNode = node
  elif node.name == "AnimatedNode":
    animatedNode = node
doAssert invisibleNode != nil
doAssert animatedNode != nil
doAssert invisibleNode.visible == false
doAssert animatedNode.visible == true
applyClipAt(visibilityModel.animations[0], 0.75)
doAssert invisibleNode.visible == false
doAssert animatedNode.visible == true
applyClipAt(visibilityModel.animations[0], 1.0)
doAssert invisibleNode.visible == false
doAssert animatedNode.visible == false

echo "Testing glTF cameras."
let cameraModel = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "buffers": [],
    "bufferViews": [],
    "accessors": [],
    "images": [],
    "textures": [],
    "samplers": [],
    "materials": [],
    "meshes": [],
    "cameras": [
      {
        "name": "PerspectiveCamera",
        "type": "perspective",
        "perspective": {
          "yfov": 0.78539816339,
          "znear": 0.1,
          "zfar": 50.0
        }
      },
      {
        "name": "OrthoCamera",
        "type": "orthographic",
        "orthographic": {
          "xmag": 2.0,
          "ymag": 1.5,
          "znear": 0.01,
          "zfar": 100.0
        }
      }
    ],
    "nodes": [
      {
        "name": "PerspectiveNode",
        "camera": 0
      },
      {
        "name": "OrthoNode",
        "camera": 1
      }
    ],
    "scenes": [{"nodes": [0, 1]}],
    "scene": 0,
    "animations": []
  },
  ".",
  @[]
)
let perspectiveNode = cameraModel["PerspectiveNode"]
let orthoNode = cameraModel["OrthoNode"]
doAssert perspectiveNode != nil
doAssert orthoNode != nil
doAssert perspectiveNode.camera != nil
doAssert orthoNode.camera != nil
doAssert perspectiveNode.camera.kind == PerspectiveLens
doAssert orthoNode.camera.kind == OrthographicLens
doAssert abs(perspectiveNode.camera.perspective.yfov - 0.7853982) < 0.0001
doAssert abs(orthoNode.camera.orthographic.xmag - 2.0) < 0.0001

echo "Testing primitive mode parsing."
let primitiveModeBuffer =
  "\0\0\0\0" &
  "\0\0\0\0" &
  "\0\0\0\0" &
  "\0\0\x80\x3f" &
  "\0\0\0\0" &
  "\0\0\0\0"
let primitiveModeModel = loadModelJson(
  %*{
    "asset": {"version": "2.0"},
    "buffers": [
      {
        "byteLength": 24
      }
    ],
    "bufferViews": [
      {"buffer": 0, "byteOffset": 0, "byteLength": 24}
    ],
    "accessors": [
      {"bufferView": 0, "componentType": 5126, "count": 2, "type": "VEC3"}
    ],
    "images": [],
    "textures": [],
    "samplers": [],
    "materials": [],
    "meshes": [
      {
        "name": "LineStripMesh",
        "primitives": [
          {
            "attributes": {
              "POSITION": 0
            },
            "mode": 3
          }
        ]
      }
    ],
    "nodes": [
      {
        "name": "LineStripNode",
        "mesh": 0
      }
    ],
    "scenes": [{"nodes": [0]}],
    "scene": 0,
    "animations": []
  },
  ".",
  @[primitiveModeBuffer]
)
let lineStripNode = primitiveModeModel["LineStripNode"]
doAssert lineStripNode != nil
doAssert lineStripNode.mesh != nil
doAssert lineStripNode.mesh.primitives.len == 1
doAssert lineStripNode.mesh.primitives[0].mode.int == 3

let tmpDir = "tmp"
if dirExists(tmpDir):
  removeDir(tmpDir)
createDir(tmpDir)

echo "Testing GLB image write modes."
let
  outDir = joinPath(tmpDir, "out_image_modes")
  externalPath = joinPath(outDir, "external.glb")
  embeddedPath = joinPath(outDir, "embedded.glb")
  externalImagePath = joinPath(outDir, "named_diffuse.png")
if dirExists(outDir):
  removeDir(outDir)
createDir(outDir)

var image = newImage(1, 1)
image[0, 0] = rgbx(255, 0, 0, 255)

let material = Material(
  name: "TestMaterial",
  baseColor: image,
  baseColorName: "named_diffuse.png"
)
let primitive = Primitive(
  points: @[vec3(0, 0, 0)],
  material: material
)
let mesh = Mesh(
  name: "TestMesh",
  primitives: @[primitive]
)
let rootNode = Node(
  name: "Root",
  visible: true,
  pos: vec3(0, 0, 0),
  rot: quat(0, 0, 0, 1),
  scale: vec3(1, 1, 1),
  mesh: mesh
)

writeGLB(rootNode, externalPath, iwmExternal)
doAssert fileExists(externalPath)
doAssert fileExists(externalImagePath)
let externalModel = readGltfFile(externalPath)
doAssert externalModel.root.nodes.len == 1
let externalPrimitive = externalModel.root.nodes[0].mesh.primitives[0]
doAssert externalPrimitive.material.baseColorName == "named_diffuse.png"

writeGLB(rootNode, embeddedPath, iwmEmbedded)
doAssert fileExists(embeddedPath)
let embeddedModel = readGltfFile(embeddedPath)
doAssert embeddedModel.root.nodes.len == 1
let embeddedPrimitive = embeddedModel.root.nodes[0].mesh.primitives[0]
doAssert embeddedPrimitive.material.baseColorName == "named_diffuse.png"

echo "Testing placeholder maps are not written back."
# The reader fills empty texture slots with 1x1 constant images; writing
# those out would add meaningless textures the source file never had.
let
  placeholderDir = joinPath(tmpDir, "out_placeholder")
  untexturedGltfPath = joinPath(placeholderDir, "untextured.gltf")
  untexturedBufferPath = joinPath(placeholderDir, "untextured.bin")
  placeholderPath = joinPath(placeholderDir, "placeholder.glb")
createDir(placeholderDir)
writeBytes(
  untexturedBufferPath,
  @[
    0x00'u8, 0x00, 0x00, 0x00,
    0x00'u8, 0x00, 0x00, 0x00,
    0x00'u8, 0x00, 0x00, 0x00
  ]
)
writeFile(
  untexturedGltfPath,
  $(%*{
    "asset": {"version": "2.0"},
    "buffers": [{"byteLength": 12, "uri": "untextured.bin"}],
    "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": 12}],
    "accessors": [
      {"bufferView": 0, "componentType": 5126, "count": 1, "type": "VEC3"}
    ],
    "materials": [{"pbrMetallicRoughness": {}}],
    "meshes": [
      {"primitives": [{"attributes": {"POSITION": 0}, "material": 0}]}
    ],
    "nodes": [{"name": "Untextured", "mesh": 0}],
    "scenes": [{"nodes": [0]}],
    "scene": 0
  })
)

let untexturedModel = readGltfFile(untexturedGltfPath)
let untexturedMat =
  untexturedModel.root["Untextured"].mesh.primitives[0].material
doAssert untexturedMat.baseColorPlaceholder
doAssert untexturedMat.metallicRoughnessPlaceholder
doAssert untexturedMat.normalPlaceholder
doAssert untexturedMat.occlusionPlaceholder
doAssert untexturedMat.emissivePlaceholder

writeGLB(untexturedModel.root, placeholderPath, iwmExternal)
doAssert fileExists(placeholderPath)
# A written texture would land next to the .glb as a sidecar image.
for kind, path in walkDir(placeholderDir):
  doAssert path.extractFilename() in [
    "untextured.gltf", "untextured.bin", "placeholder.glb"
  ], "placeholder written as a texture: " & path
let placeholderModel = readGltfFile(placeholderPath)
let placeholderMat =
  placeholderModel.root["Untextured"].mesh.primitives[0].material
doAssert placeholderMat.baseColorPlaceholder
doAssert placeholderMat.emissivePlaceholder

echo "Testing EXT_texture_webp source selection."
let
  webpOutDir = joinPath(tmpDir, "out_webp")
  webpGltfPath = joinPath(webpOutDir, "webp_test.gltf")
  webpBufferPath = joinPath(webpOutDir, "webp_test.bin")
  fallbackPath = joinPath(webpOutDir, "fallback.png")
  preferredPath = joinPath(webpOutDir, "preferred.webp")
const PreferredWebp =
  "UklGRhwAAABXRUJQVlA4TA8AAAAvAAAAAAcQ0f/+ByKi/wEA"
if dirExists(webpOutDir):
  removeDir(webpOutDir)
createDir(webpOutDir)
var fallbackImage = newImage(1, 1)
fallbackImage[0, 0] = rgbx(255, 0, 0, 255)
fallbackImage.writeFile(fallbackPath)
writeFile(preferredPath, base64.decode(PreferredWebp))
writeBytes(
  webpBufferPath,
  @[
    0x00'u8, 0x00, 0x00, 0x00,
    0x00'u8, 0x00, 0x00, 0x00,
    0x00'u8, 0x00, 0x00, 0x00
  ]
)
writeFile(
  webpGltfPath,
  $(%*{
    "asset": {"version": "2.0"},
    "extensionsRequired": ["EXT_texture_webp"],
    "extensionsUsed": ["EXT_texture_webp"],
    "buffers": [
      {
        "byteLength": 12,
        "uri": "webp_test.bin"
      }
    ],
    "bufferViews": [
      {"buffer": 0, "byteOffset": 0, "byteLength": 12}
    ],
    "accessors": [
      {"bufferView": 0, "componentType": 5126, "count": 1, "type": "VEC3"}
    ],
    "images": [
      {
        "uri": "fallback.png",
        "name": "fallback"
      },
      {
        "uri": "preferred.webp",
        "name": "preferred"
      }
    ],
    "textures": [
      {
        "source": 0,
        "extensions": {
          "EXT_texture_webp": {
            "source": 1
          }
        }
      }
    ],
    "samplers": [],
    "materials": [
      {
        "pbrMetallicRoughness": {
          "baseColorTexture": {
            "index": 0
          }
        }
      }
    ],
    "meshes": [
      {
        "primitives": [
          {
            "attributes": {
              "POSITION": 0
            },
            "material": 0
          }
        ]
      }
    ],
    "nodes": [
      {
        "name": "WebpNode",
        "mesh": 0
      }
    ],
    "scenes": [{"nodes": [0]}],
    "scene": 0,
    "animations": []
  })
)
let webpFile = readGltfFile(webpGltfPath)
let webpNode = webpFile.root["WebpNode"]
doAssert webpNode != nil
doAssert webpNode.mesh != nil
doAssert webpNode.mesh.primitives.len == 1
let webpMaterial = webpNode.mesh.primitives[0].material
doAssert webpMaterial != nil
doAssert webpMaterial.baseColorName == "preferred"
doAssert webpMaterial.baseColor != nil
doAssert webpMaterial.baseColor[0, 0] == rgbx(0, 0, 255, 255)
