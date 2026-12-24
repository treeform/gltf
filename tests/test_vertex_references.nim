## Models whose parts do not agree must fail to load instead of reaching a GPU.
import
  std/[json, strutils],
  flatty/binny,
  ../src/gltf/[common, models, reader]

proc fixture(): tuple[doc: JsonNode, buffer: string] =
  ## One skinned triangle with indices, texture coordinates and a morph target.
  for value in [0'f32, 0, 0, 1, 0, 0, 0, 1, 0]:
    result.buffer.addFloat32(value)
  for value in [0'f32, 0, 1, 0, 0, 1]:
    result.buffer.addFloat32(value)
  for index in [0'u16, 1, 2, 0]:
    result.buffer.addUint16(index)
  for vertex in 0 ..< 3:
    for joint in [0'u8, 1, 0, 0]:
      result.buffer.addUint8(joint)
  for vertex in 0 ..< 3:
    for weight in [0.5'f32, 0.5, 0, 0]:
      result.buffer.addFloat32(weight)
  for index in [0'u32, 1, 2]:
    result.buffer.addUint32(index)
  result.doc = %*{
    "asset": {"version": "2.0"},
    "buffers": [{"byteLength": 140}],
    "bufferViews": [
      {"buffer": 0, "byteOffset": 0, "byteLength": 36},
      {"buffer": 0, "byteOffset": 36, "byteLength": 24},
      {"buffer": 0, "byteOffset": 60, "byteLength": 8},
      {"buffer": 0, "byteOffset": 68, "byteLength": 12},
      {"buffer": 0, "byteOffset": 80, "byteLength": 48},
      {"buffer": 0, "byteOffset": 128, "byteLength": 12}
    ],
    "accessors": [
      {"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3"},
      {"bufferView": 1, "componentType": 5126, "count": 3, "type": "VEC2"},
      {"bufferView": 2, "componentType": 5123, "count": 3, "type": "SCALAR"},
      {"bufferView": 3, "componentType": 5121, "count": 3, "type": "VEC4"},
      {"bufferView": 4, "componentType": 5126, "count": 3, "type": "VEC4"},
      {"bufferView": 5, "componentType": 5125, "count": 3, "type": "SCALAR"},
      {"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3"}
    ],
    "meshes": [{"primitives": [{
      "attributes": {
        "POSITION": 0, "TEXCOORD_0": 1, "JOINTS_0": 3, "WEIGHTS_0": 4
      },
      "indices": 2,
      "targets": [{"POSITION": 6}]
    }]}],
    "skins": [{"joints": [1, 2]}],
    "nodes": [{"mesh": 0, "skin": 0, "children": [1]}, {"children": [2]}, {}],
    "scenes": [{"nodes": [0]}],
    "scene": 0
  }

proc load(doc: JsonNode, buffer: string): Node =
  loadModelJson(doc, "", @[buffer])

proc jointIds(root: Node): seq[JointIds] =
  for node in root.walkNodes():
    if node.mesh != nil:
      result.add node.mesh.primitives[0].jointIds

template rejects(message: string, edit: untyped) =
  ## Applies one edit to a valid file and expects a clean loading error.
  block:
    var (doc {.inject.}, buffer {.inject.}) = fixture()
    edit
    var error = ""
    try:
      discard load(doc, buffer)
    except GltfError as e:
      error = e.msg
    doAssert message in error, "Expected '" & message & "', got '" & error & "'"

echo "Testing vertex, joint and node references."
block:
  let (doc, buffer) = fixture()
  doAssert load(doc, buffer).jointIds.len == 3

for value in ['\x03', '\xff']:
  rejects("Index exceeds vertex count"):
    buffer[64] = value
  rejects("Index exceeds vertex count"):
    doc["meshes"][0]["primitives"][0]["indices"] = %5
    buffer[136] = value

for (accessor, name) in [(1, "TEXCOORD_0"), (3, "JOINTS_0"), (4, "WEIGHTS_0"),
    (6, "Morph target POSITION")]:
  block:
    rejects(name & " count does not match POSITION"):
      doc["accessors"][accessor]["count"] = %2

rejects("Joint index exceeds skin"):
  buffer[69] = '\x02'
block:
  # A joint without weight may hold anything. It must not reach the shader.
  var (doc, buffer) = fixture()
  buffer[70] = '\xc8'
  doAssert load(doc, buffer).jointIds[0] == [0'u16, 1, 0, 0]
rejects("fewer inverse bind matrices"):
  buffer.add newString(64)
  doc["buffers"][0]["byteLength"] = %204
  doc["bufferViews"].add %*{"buffer": 0, "byteOffset": 140, "byteLength": 64}
  doc["accessors"].add %*{
    "bufferView": 6, "componentType": 5126, "count": 1, "type": "MAT4"
  }
  doc["skins"][0]["inverseBindMatrices"] = %7

rejects("more than one parent"):
  doc["nodes"][2]["children"] = %*[0]
rejects("more than one parent"):
  doc["nodes"][1]["children"] = %*[1]
rejects("Invalid node index"):
  doc["nodes"][2]["children"] = %*[9]
block:
  # Two scenes may show the same node.
  var (doc, buffer) = fixture()
  doc["scenes"].add %*{"nodes": [0]}
  doAssert load(doc, buffer).jointIds.len == 3
