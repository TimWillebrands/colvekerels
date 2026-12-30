#!/usr/bin/env python3
"""Writes slarp/toverlantaarn/vk.slarp: the part of Vulkan that the renderer uses.

    tools/maak_vk.py /usr/share/vulkan/registry/vk.xml

vk.xml is the registry of Khronos (package vulkan-headers, or the repository
KhronosGroup/Vulkan-Headers). Need another call, struct or constant? Add its name
to a list below and run this again; do not edit vk.slarp.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "slarp/toverlantaarn/vk.slarp"

# Called without an instance, with one, and with a device.
GLOBAL = "CreateInstance EnumerateInstanceLayerProperties"
INSTANCE = """DestroyInstance EnumeratePhysicalDevices GetPhysicalDeviceProperties2 GetPhysicalDeviceFeatures2
GetPhysicalDeviceMemoryProperties GetPhysicalDeviceQueueFamilyProperties EnumerateDeviceExtensionProperties
CreateDevice GetDeviceProcAddr"""
DEVICE = """DestroyDevice GetDeviceQueue DeviceWaitIdle QueueSubmit2
CreateBuffer DestroyBuffer GetBufferMemoryRequirements BindBufferMemory GetBufferDeviceAddress
CreateImage DestroyImage GetImageMemoryRequirements BindImageMemory CreateImageView DestroyImageView CreateSampler DestroySampler
AllocateMemory FreeMemory MapMemory GetMemoryFdKHR GetMemoryWin32HandleKHR
CreateDescriptorSetLayout DestroyDescriptorSetLayout CreateDescriptorPool DestroyDescriptorPool AllocateDescriptorSets UpdateDescriptorSets
CreatePipelineLayout DestroyPipelineLayout CreateShaderModule DestroyShaderModule CreateComputePipelines CreateGraphicsPipelines DestroyPipeline
CreateCommandPool DestroyCommandPool AllocateCommandBuffers ResetCommandPool BeginCommandBuffer EndCommandBuffer
CreateFence DestroyFence WaitForFences ResetFences GetFenceStatus
CreateQueryPool DestroyQueryPool GetQueryPoolResults
CreateAccelerationStructureKHR DestroyAccelerationStructureKHR GetAccelerationStructureBuildSizesKHR
GetAccelerationStructureDeviceAddressKHR CmdBuildAccelerationStructuresKHR
CmdPipelineBarrier2 CmdBindPipeline CmdBindDescriptorSets CmdPushConstants CmdDispatch CmdDispatchIndirect
CmdBeginRendering CmdEndRendering CmdSetViewport CmdSetScissor CmdBindIndexBuffer CmdDraw CmdDrawIndexed
CmdDrawIndexedIndirect CmdCopyBuffer CmdCopyBufferToImage CmdCopyImageToBuffer CmdCopyImage CmdBlitImage CmdFillBuffer
CmdClearColorImage CmdResetQueryPool CmdWriteTimestamp2"""

STRUCTS = """ApplicationInfo InstanceCreateInfo DeviceQueueCreateInfo DeviceCreateInfo ExtensionProperties
PhysicalDeviceProperties2 PhysicalDeviceFeatures2 PhysicalDeviceVulkan11Features PhysicalDeviceVulkan12Features PhysicalDeviceVulkan13Features
PhysicalDeviceAccelerationStructureFeaturesKHR PhysicalDeviceRayQueryFeaturesKHR PhysicalDeviceAccelerationStructurePropertiesKHR
PhysicalDeviceMemoryProperties QueueFamilyProperties
BufferCreateInfo MemoryRequirements MemoryAllocateInfo MemoryAllocateFlagsInfo MemoryDedicatedAllocateInfo BufferDeviceAddressInfo
ExportMemoryAllocateInfo ImportMemoryFdInfoKHR MemoryGetFdInfoKHR ImportMemoryWin32HandleInfoKHR MemoryGetWin32HandleInfoKHR
ExternalMemoryImageCreateInfo
ImageCreateInfo ImageViewCreateInfo SamplerCreateInfo
DescriptorSetLayoutCreateInfo DescriptorSetLayoutBinding DescriptorSetLayoutBindingFlagsCreateInfo DescriptorPoolCreateInfo DescriptorPoolSize
DescriptorSetAllocateInfo WriteDescriptorSet DescriptorImageInfo WriteDescriptorSetAccelerationStructureKHR
PipelineLayoutCreateInfo PushConstantRange ShaderModuleCreateInfo PipelineShaderStageCreateInfo ComputePipelineCreateInfo
GraphicsPipelineCreateInfo PipelineRenderingCreateInfo PipelineVertexInputStateCreateInfo PipelineInputAssemblyStateCreateInfo
PipelineViewportStateCreateInfo PipelineRasterizationStateCreateInfo PipelineMultisampleStateCreateInfo PipelineDepthStencilStateCreateInfo
PipelineColorBlendStateCreateInfo PipelineColorBlendAttachmentState PipelineDynamicStateCreateInfo
RenderingInfo RenderingAttachmentInfo Viewport Rect2D
CommandPoolCreateInfo CommandBufferAllocateInfo CommandBufferBeginInfo SubmitInfo2 CommandBufferSubmitInfo FenceCreateInfo
DependencyInfo MemoryBarrier2 ImageMemoryBarrier2
BufferCopy BufferImageCopy ImageBlit ImageCopy ImageSubresourceRange QueryPoolCreateInfo
AccelerationStructureCreateInfoKHR AccelerationStructureBuildGeometryInfoKHR AccelerationStructureGeometryKHR
AccelerationStructureBuildRangeInfoKHR AccelerationStructureBuildSizesInfoKHR AccelerationStructureDeviceAddressInfoKHR
AccelerationStructureGeometryTrianglesDataKHR AccelerationStructureGeometryInstancesDataKHR"""

# Every value of these, without the name of the enum in front.
ENUMS = "VkFormat VkImageLayout VkCullModeFlagBits VkCompareOp VkBlendFactor"
# And these alone.
CONSTANTS = """PIPELINE_STAGE_2_ALL_COMMANDS_BIT PIPELINE_STAGE_2_HOST_BIT ACCESS_2_MEMORY_READ_BIT ACCESS_2_MEMORY_WRITE_BIT ACCESS_2_HOST_READ_BIT
BUFFER_USAGE_TRANSFER_SRC_BIT BUFFER_USAGE_TRANSFER_DST_BIT BUFFER_USAGE_STORAGE_BUFFER_BIT BUFFER_USAGE_INDEX_BUFFER_BIT
BUFFER_USAGE_INDIRECT_BUFFER_BIT BUFFER_USAGE_SHADER_DEVICE_ADDRESS_BIT BUFFER_USAGE_ACCELERATION_STRUCTURE_STORAGE_BIT_KHR
BUFFER_USAGE_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT_KHR
IMAGE_USAGE_TRANSFER_SRC_BIT IMAGE_USAGE_TRANSFER_DST_BIT IMAGE_USAGE_SAMPLED_BIT IMAGE_USAGE_STORAGE_BIT IMAGE_USAGE_COLOR_ATTACHMENT_BIT
IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT IMAGE_ASPECT_COLOR_BIT IMAGE_ASPECT_DEPTH_BIT
MEMORY_PROPERTY_DEVICE_LOCAL_BIT MEMORY_PROPERTY_HOST_VISIBLE_BIT MEMORY_PROPERTY_HOST_COHERENT_BIT MEMORY_PROPERTY_HOST_CACHED_BIT
QUEUE_GRAPHICS_BIT QUEUE_COMPUTE_BIT SHADER_STAGE_ALL SHADER_STAGE_VERTEX_BIT SHADER_STAGE_FRAGMENT_BIT SHADER_STAGE_COMPUTE_BIT
DESCRIPTOR_TYPE_SAMPLED_IMAGE DESCRIPTOR_TYPE_STORAGE_IMAGE DESCRIPTOR_TYPE_SAMPLER DESCRIPTOR_TYPE_ACCELERATION_STRUCTURE_KHR
PHYSICAL_DEVICE_TYPE_DISCRETE_GPU PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_FD_BIT
EXTERNAL_MEMORY_HANDLE_TYPE_OPAQUE_WIN32_BIT"""

registry = ET.parse(sys.argv[1]).getroot()


def vulkan(element):
    return "vulkan" in (element.get("api") or "vulkan").split(",")


types = {t.get("name") or (t.findtext("name") or ""): t for t in registry.find("types") if t.tag == "type" and vulkan(t)}
commands = {}
for c in registry.iter("command"):
    if c.find("proto") is not None and vulkan(c):
        commands[c.findtext("proto/name")] = c
for c in registry.iter("command"):
    if c.get("alias") and c.get("name"):
        commands.setdefault(c.get("name"), commands.get(c.get("alias")))

values = {}


def note_value(e, number):
    name = e.get("name")
    if not vulkan(e):
        return
    if e.get("value") is not None:
        values[name] = e.get("value")
    elif e.get("bitpos") is not None:
        values[name] = str(1 << int(e.get("bitpos")))
    elif e.get("offset") is not None:
        n = 1000000000 + (int(e.get("extnumber") or number) - 1) * 1000 + int(e.get("offset"))
        values[name] = str(-n if e.get("dir") == "-" else n)
    elif e.get("alias"):
        values.setdefault(name, "=" + e.get("alias"))


members = {}
for group in registry.iter("enums"):
    for e in group.iter("enum"):
        note_value(e, None)
        members.setdefault(group.get("name"), []).append(e.get("name"))
for part in list(registry.iter("feature")) + list(registry.iter("extension")):
    for e in part.iter("enum"):
        note_value(e, part.get("number"))


def value_of(name):
    text = values[name]
    if text.startswith("="):
        return value_of(text[1:])
    text = text.strip("()")
    if not text.startswith("0x"):
        text = text.rstrip("ULF")
    if text.startswith("~"):
        return -1
    return int(text, 0)


BASE = {
    "uint8_t": ("u8", 1), "char": ("u8", 1), "uint32_t": ("u32", 4), "int32_t": ("i32", 4), "int": ("i32", 4),
    "float": ("f32", 4), "uint64_t": ("i64", 8), "size_t": ("i64", 8), "VkBool32": ("u32", 4), "VkFlags": ("u32", 4),
    "VkFlags64": ("i64", 8), "VkDeviceSize": ("i64", 8), "VkDeviceAddress": ("i64", 8), "int64_t": ("i64", 8),
    "HANDLE": ("i64", 8), "LPCWSTR": ("i64", 8),
}


def base_of(name):
    """What a type is in memory, or None for a struct or a union."""
    if name in BASE:
        return BASE[name]
    t = types[name]
    category = t.get("category")
    if t.get("alias"):
        return base_of(t.get("alias"))
    if category in ("struct", "union"):
        return None
    if category in ("handle", "funcpointer"):
        return ("i64", 8)
    if category == "enum":
        return ("i32", 4)
    if category == "bitmask":
        return ("i64", 8) if "VkFlags64" in "".join(t.itertext()) else ("u32", 4)
    if category == "basetype":
        return base_of(t.findtext("type"))
    raise SystemExit(f"maak_vk: do not know the type {name}")


def layout(name):
    """[(path, offset, kind)], size, alignment of a struct, as C lays it out."""
    t = types[name]
    if t.get("alias"):
        return layout(t.get("alias"))
    fields, at, widest, largest = [], 0, 1, 0
    for m in t.findall("member"):
        if not vulkan(m):
            continue
        text = "".join(x for x in m.itertext())
        if m.find("comment") is not None:
            text = text.replace(m.findtext("comment") or "", "")
        field, of = m.findtext("name"), m.findtext("type")
        count = 1
        for n in re.findall(r"\[(\w+)\]", text):
            count *= int(n) if n.isdigit() else value_of(n)
        if "*" in text:
            inner, size, align = [("", 0, "i64")], 8, 8
        elif base_of(of):
            kind, size = base_of(of)
            inner, align = [("", 0, kind)], size
        else:
            inner, size, align = layout(of)
        start = 0 if t.get("category") == "union" else (at + align - 1) // align * align
        for i in range(min(count, 32)):
            for path, offset, kind in inner:
                full = field + (f".{i}" if count > 1 else "") + (f".{path}" if path else "")
                fields.append((full, start + i * size + offset, kind))
        at = start + size * count
        largest = max(largest, at)
        widest = max(widest, align)
    return fields, (largest + widest - 1) // widest * widest, widest


out = []
say = out.append
say("""; Generated by tools/maak_vk.py from the Vulkan registry. Do not edit.
;
; Structs. (Vk.BufferCreateInfo size 64 usage 32) makes one, with zeroes in what is
; not named and its sType filled in, and gives its address, an Int. A field of a
; field is `extent.width`, an element of an array `offsets.1`. The memory is taken
; in turns from one ring: good for the call it is made for, not to keep. The same
; with a ! writes at an address: (Vk.BufferCopy! at size 64). X-size is its size, and (Vk.X-at field) where a field lies.
;
; Calls. (Vk.CmdDispatch commands 8 8 1): handles, addresses and numbers are Ints. A
; call that can fail gives a VkResult, 0 when it went well.
(include "std.slarp")

(defmodule Vk
  (register dlopen (Fn [(Ptr Byte) Int32] (Ptr Byte)))
  (register dlsym (Fn [(Ptr Byte) (Ptr Byte)] (Ptr Byte)))
  (register memset (Fn [(Ptr Byte) Int32 Int] (Ptr Byte)))

  (def RING 1048576)
  (def ring (static Byte 1048576 16))
  (def used 0)
  ; Zeroed memory for one call.
  (sig room (Fn [Int] Int))
  (defn room [size]
    (let [padded (* 16 (/ (+ size 15) 16))]
      (do (assert (<= padded RING) "vk: that does not fit in the ring")
          (when (> (+ used padded) RING) (set! used 0))
          (let [at (Pointer.add ring used)]
            (do (set! used (+ used padded)) (memset at 0i32 padded) (Pointer.address at))))))

  (defndynamic field [name table]
    (cond (empty? table) (macro-error "vk: the struct has no such field")
          (= name (car (car table))) (car table)
          (field name (cdr table))))
  (defndynamic put [at entry value]
    (let [place `(+ %at %(nth entry 1)) kind (nth entry 2)]
      (cond (= kind 'i64) `(Pointer.set! (Pointer.at Int %place) 0 %value)
            (= kind 'u32) `(Pointer.set! (Pointer.at UInt32 %place) 0 (cast UInt32 %value))
            (= kind 'i32) `(Pointer.set! (Pointer.at Int32 %place) 0 (cast Int32 %value))
            (= kind 'f32) `(Pointer.set! (Pointer.at Float32 %place) 0 (cast Float32 %value))
            `(Pointer.set! (Pointer.at Byte %place) 0 (cast Byte %value)))))
  (defndynamic puts [at table sets]
    (if (empty? sets) '() (cons (put at (field (car sets) table) (nth sets 1)) (puts at table (cdr (cdr sets))))))
  (defndynamic typed [type] (if (= type 0) '() (list `(Pointer.set! (Pointer.at Int32 at) 0 %(Symbol.concat type 'i32)))))
""")

for name in STRUCTS.split():
    fields, size, _ = layout("Vk" + name)
    kind = next((m.get("values") for m in types["Vk" + name].findall("member") if m.findtext("name") == "sType"), None)
    number = value_of(kind) if kind else None
    table = " ".join(f"({path} {offset} {k})" for path, offset, k in fields if path != "sType")
    start = f"(Pointer.set! (Pointer.at Int32 at) 0 {number}i32) " if kind else ""
    say(f"  (def {name}-size {size})")
    say(f"  (defndynamic {name}-fields [] '({table}))")
    say(f"  (defmacro {name}-at [name] (nth (field name ({name}-fields)) 1))")
    say(f"  (defmacro {name} [:rest sets] `(let [at (room {size})] (do {start}%@(puts 'at ({name}-fields) sets) at)))")
    say(f"  (defmacro {name}! [place :rest sets] `(let [at %place] (do {start}%@(puts 'at ({name}-fields) sets))))")

say("")
done = set()
for enum in ENUMS.split():
    group = next(k for k in members if k == enum)
    for name in members[group]:
        if name in values and name not in done and re.search(r"_(EXT|KHR|IMG|NV|QCOM|ARM|VALVE)$", name) is None and "ASTC" not in name \
                and "420" not in name and "422" not in name and "444" not in name:
            done.add(name)
            say(f"  (def {name[3:]} {value_of(name)})")
for name in CONSTANTS.split():
    say(f"  (def {name} {value_of('VK_' + name)})")

say("")
listed = [(n, "global") for n in GLOBAL.split()] + [(n, "instance") for n in INSTANCE.split()] + [(n, "device") for n in DEVICE.split()]
say(f"  (def calls (static Int {len(listed)}))   ; their addresses")
SLARP = {"i64": "Int", "u32": "UInt32", "i32": "Int32", "f32": "Float32", "u8": "Byte"}
for i, (name, _) in enumerate(listed):
    c = commands["vk" + name]
    takes, passes, names = [], [], []
    for n, p in enumerate(p for p in c.findall("param") if vulkan(p)):
        kind = "i64" if "*" in "".join(p.itertext()) or "[" in "".join(p.itertext()) else base_of(p.findtext("type"))[0]
        a = chr(ord("a") + n)
        names.append(a)
        takes.append(SLARP[kind])
        passes.append(a if kind == "i64" else f"(cast {SLARP[kind]} {a})")
    gives = c.findtext("proto/type")
    back = "Unit" if gives == "void" else "Int32" if gives == "VkResult" else "Int"
    outer = " ".join("Float64" if t == "Float32" else "Int" for t in takes)
    body = f"(Pointer.call (Fn [{' '.join(takes)}] {back}) (Pointer.at Byte (Pointer.get calls {i})) {' '.join(passes)})"
    say(f"  (sig {name} (Fn [{outer}] {'Unit' if back == 'Unit' else 'Int'}))")
    say(f"  (defn {name} [{' '.join(names)}] {'(cast Int ' + body + ')' if back == 'Int32' else body})")

g, n, d = len(GLOBAL.split()), len(INSTANCE.split()), len(DEVICE.split())
quoted = " ".join(f'"vk{name}"' for name, _ in listed)
say(f"""
  (def finder 0)   ; vkGetInstanceProcAddr
  (defn names [] [{quoted}])
  ; Looks up the calls from `from` to `to`. A call that is not there stays 0.
  (sig find! (Fn [Int Int Int Int] Unit))
  (defn find! [by owner from to]
    (let [all (names)] (for [i from to]
      (Pointer.set! calls i
        (Pointer.address (Pointer.call (Fn [Int (Ptr Byte)] (Ptr Byte)) (Pointer.at Byte by) owner @(Array.nth &all i)))))))
  ; Whether this machine has Vulkan. Finds the calls that need no instance.
  (sig load! (Fn [] Bool))
  (defn load! []
    (let [tried [\"libvulkan.so.1\" \"vulkan-1.dll\" \"libvulkan.1.dylib\" \"libMoltenVK.dylib\"] library (the (Ptr Byte) (Pointer.null)) i 0]
      (do (while (and (Pointer.null? library) (< i (Array.length &tried)))
            (do (set! library (dlopen @(Array.nth &tried i) 2i32)) (set! i (+ i 1))))
          (if (Pointer.null? library)
            false
            (do (set! finder (Pointer.address (dlsym library \"vkGetInstanceProcAddr\")))
                (find! finder 0 0 {g})
                (/= (Pointer.get calls 0) 0))))))
  (sig with-instance! (Fn [Int] Unit))
  (defn with-instance! [instance] (find! finder instance {g} {g + n}))
  (sig with-device! (Fn [Int] Unit))
  (defn with-device! [device] (find! (Pointer.get calls {g + n - 1}) device {g + n} {g + n + d})))""")

OUT.write_text("\n".join(out) + "\n")
print(f"maak_vk: {OUT} ({len(STRUCTS.split())} structs, {len(listed)} calls)")
