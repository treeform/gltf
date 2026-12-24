## Malformed files must raise GltfError before the reader leaves its buffers.
import
  std/[json, strutils],
  flatty/binny,
  ../src/gltf/[common, models, reader],
  vmath

proc fixture(): tuple[doc: JsonNode, buffer: string] =
  ## One triangle with 16-bit indices, byte colors and a sparse position.
  for value in [0'f32, 0, 0, 1, 0, 0, 0, 1, 0]:
    result.buffer.addFloat32(value)
  for index in [0'u16, 1, 2, 0]:
    result.buffer.addUint16(index)
  for index in [0'u32, 1, 2]:
    result.buffer.addUint32(index)
  for value in 0 ..< 12:
    result.buffer.addUint8(value.uint8)
  result.buffer.addUint32(2)
  for value in [0'f32, 5, 0]:
    result.buffer.addFloat32(value)
  result.doc = %*{
    "asset": {"version": "2.0"},
    "buffers": [{"byteLength": 84}],
    "bufferViews": [
      {"buffer": 0, "byteOffset": 0, "byteLength": 36},
      {"buffer": 0, "byteOffset": 36, "byteLength": 8},
      {"buffer": 0, "byteOffset": 44, "byteLength": 12},
      {"buffer": 0, "byteOffset": 56, "byteLength": 12},
      {"buffer": 0, "byteOffset": 68, "byteLength": 4},
      {"buffer": 0, "byteOffset": 72, "byteLength": 12}
    ],
    "accessors": [
      {
        "bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3",
        "sparse": {
          "count": 1,
          "indices": {"bufferView": 4, "componentType": 5125},
          "values": {"bufferView": 5}
        }
      },
      {"bufferView": 1, "componentType": 5123, "count": 3, "type": "SCALAR"},
      {"bufferView": 2, "componentType": 5125, "count": 3, "type": "SCALAR"},
      {
        "bufferView": 3, "componentType": 5121, "normalized": true,
        "count": 3, "type": "VEC4"
      }
    ],
    "meshes": [{"primitives": [
      {"attributes": {"POSITION": 0, "COLOR_0": 3}, "indices": 1},
      {"attributes": {"POSITION": 0, "COLOR_0": 3}, "indices": 2}
    ]}],
    "nodes": [{"mesh": 0}],
    "scenes": [{"nodes": [0]}],
    "scene": 0
  }

proc load(doc: JsonNode, buffer: string): Node =
  loadModelJson(doc, "", @[buffer])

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

echo "Testing accessor and bufferView bounds."
block:
  let (doc, buffer) = fixture()
  var primitives: seq[Primitive]
  for node in load(doc, buffer).walkNodes():
    if node.mesh != nil:
      primitives.add node.mesh.primitives
  doAssert primitives.len == 2
  doAssert primitives[0].indices16 == @[0'u16, 1, 2]
  doAssert primitives[1].indices32 == @[0'u32, 1, 2]
  doAssert primitives[0].colors.len == 3
  doAssert primitives[0].points[2].y == 5

# Every direct copy and every element reader shares the same range check.
for accessor in 0 .. 3:
  for count in [5, 48_000, 300_000_000, int.high]:
    rejects("Accessor range exceeds bufferView"):
      doc["accessors"][accessor]["count"] = %count
  rejects("Invalid accessor count"):
    doc["accessors"][accessor]["count"] = %(-1)
  for offset in [-4, 1_000, int.high]:
    rejects("Invalid Accessor byteOffset"):
      doc["accessors"][accessor]["byteOffset"] = %offset
  for view in [-2, 6]:
    rejects("Invalid Accessor bufferView"):
      doc["accessors"][accessor]["bufferView"] = %view

rejects("Accessor range exceeds bufferView"):
  doc["bufferViews"][0]["byteStride"] = %int.high
rejects("Accessor has no bufferView"):
  doc["accessors"][1].delete("bufferView")

for length in [85, int.high]:
  rejects("bufferView range exceeds buffer"):
    doc["bufferViews"][0]["byteLength"] = %length
for offset in [-1, 85, int.high]:
  rejects("bufferView range exceeds buffer"):
    doc["bufferViews"][0]["byteOffset"] = %offset
for index in [-1, 1]:
  rejects("Invalid bufferView buffer"):
    doc["bufferViews"][0]["buffer"] = %index
rejects("Invalid bufferView byteStride"):
  doc["bufferViews"][0]["byteStride"] = %(-12)

rejects("Invalid sparse accessor count"):
  doc["accessors"][0]["sparse"]["count"] = %4
rejects("Sparse indices range exceeds bufferView"):
  doc["accessors"][0]["sparse"]["count"] = %2
rejects("Sparse values range exceeds bufferView"):
  doc["bufferViews"][5]["byteLength"] = %8
rejects("Sparse index exceeds accessor count"):
  buffer[68] = '\x03'
