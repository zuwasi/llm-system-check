#!/usr/bin/env bash

set -u

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

print_section() {
  printf '\n==== %s ====\n' "$1"
}

get_total_ram_gib() {
  awk '/MemTotal/ { printf "%d", $2 / 1024 / 1024 }' /proc/meminfo 2>/dev/null
}

get_root_free_gib() {
  df -BG / 2>/dev/null | awk 'NR==2 { gsub(/G/, "", $4); print $4 }'
}

get_nvidia_vram_gib() {
  if ! command_exists nvidia-smi; then
    return 0
  fi

  nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null \
    | awk 'BEGIN { max=0 } { if ($1 > max) max=$1 } END { if (max > 0) printf "%d", max / 1024 }'
}

has_cpu_flag() {
  local flag="$1"
  grep -qw "$flag" /proc/cpuinfo 2>/dev/null
}

print_usage() {
  cat <<'EOF'
LLM System Check

Usage:
  ./llm-system-check.sh
  ./llm-system-check.sh --help

Prints Linux hardware and driver information useful for checking whether a PC
is suitable for local LLMs with LM Studio or similar tools.

No sudo is required. Optional commands such as nvidia-smi, vulkaninfo, clinfo,
and rocminfo are used when available.
EOF
}

case "${1:-}" in
  -h|--help)
    print_usage
    exit 0
    ;;
  "")
    ;;
  *)
    echo "Unknown option: $1" >&2
    print_usage >&2
    exit 2
    ;;
esac

print_section "OS"
if [ -r /etc/os-release ]; then
  . /etc/os-release
  printf 'Name: %s\n' "${PRETTY_NAME:-unknown}"
else
  echo "Could not read /etc/os-release"
fi
printf 'Kernel: %s\n' "$(uname -srmo 2>/dev/null || uname -a)"

print_section "CPU"
if command_exists lscpu; then
  lscpu | grep -E 'Model name|Architecture|CPU\(s\)|Thread\(s\) per core|Core\(s\) per socket|Socket\(s\)|Vendor ID|CPU max MHz|CPU min MHz|Flags' || true
else
  grep -m1 'model name' /proc/cpuinfo 2>/dev/null || echo "lscpu not available"
fi

printf '\nCPU acceleration flags found: '
flags_found=""
for flag in avx avx2 avx512f fma; do
  if has_cpu_flag "$flag"; then
    flags_found="${flags_found}${flag} "
  fi
done
printf '%s\n' "${flags_found:-none detected}"

print_section "Memory"
if command_exists free; then
  free -h
else
  grep MemTotal /proc/meminfo 2>/dev/null || echo "free not available"
fi

total_ram_gib="$(get_total_ram_gib || true)"
if [ -n "${total_ram_gib:-}" ]; then
  printf 'Total RAM approx: %s GiB\n' "$total_ram_gib"
fi

print_section "GPU"
if command_exists lspci; then
  lspci | grep -Ei 'vga|3d|display' || echo "No GPU found by lspci"
else
  echo "lspci not available. Install pciutils to use it."
fi

print_section "NVIDIA GPU / CUDA"
if command_exists nvidia-smi; then
  nvidia-smi
  printf '\nNVIDIA GPU summary:\n'
  nvidia-smi --query-gpu=name,memory.total,driver_version,cuda_version --format=csv 2>/dev/null || true
else
  echo "nvidia-smi not available. This usually means no NVIDIA driver/GPU is installed, or it is not on PATH."
fi

print_section "AMD / OpenCL / Vulkan checks"
if command_exists rocminfo; then
  echo "rocminfo found:"
  rocminfo 2>/dev/null | grep -E 'Name:|Marketing Name|gfx' | head -30 || true
else
  echo "rocminfo not available."
fi

if command_exists clinfo; then
  echo
  echo "OpenCL devices:"
  clinfo 2>/dev/null | grep -E 'Platform Name|Device Name|Global memory size' | head -40 || true
else
  echo "clinfo not available."
fi

if command_exists vulkaninfo; then
  echo
  echo "Vulkan summary:"
  vulkaninfo --summary 2>/dev/null || true
else
  echo "vulkaninfo not available. Install vulkan-tools if needed."
fi

print_section "Disk"
df -h / 2>/dev/null || true
if command_exists lsblk; then
  echo
  lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS 2>/dev/null || lsblk
else
  echo "lsblk not available."
fi

print_section "Loaded graphics drivers"
lsmod 2>/dev/null | grep -Ei 'nvidia|amdgpu|i915|nouveau' || echo "No common graphics kernel modules detected or lsmod unavailable."

print_section "LM Studio suitability summary"

ram_note="Unknown RAM amount."
if [ -n "${total_ram_gib:-}" ]; then
  if [ "$total_ram_gib" -lt 8 ]; then
    ram_note="RAM: ${total_ram_gib} GiB - below recommended minimum for local LLMs."
  elif [ "$total_ram_gib" -lt 16 ]; then
    ram_note="RAM: ${total_ram_gib} GiB - small 1B-3B quantized models only."
  elif [ "$total_ram_gib" -lt 32 ]; then
    ram_note="RAM: ${total_ram_gib} GiB - suitable for 3B-7B quantized models."
  elif [ "$total_ram_gib" -lt 64 ]; then
    ram_note="RAM: ${total_ram_gib} GiB - good for 7B-13B quantized models."
  else
    ram_note="RAM: ${total_ram_gib} GiB - strong for larger quantized models."
  fi
fi
echo "$ram_note"

if has_cpu_flag avx2; then
  echo "CPU: AVX2 detected - good CPU compatibility/performance baseline."
elif has_cpu_flag avx; then
  echo "CPU: AVX detected, but AVX2 not detected - CPU inference may be slower and compatibility may be reduced."
else
  echo "CPU: AVX/AVX2 not detected - local LLM performance/compatibility may be poor."
fi

nvidia_vram_gib="$(get_nvidia_vram_gib || true)"
if [ -n "${nvidia_vram_gib:-}" ]; then
  if [ "$nvidia_vram_gib" -lt 6 ]; then
    echo "GPU: NVIDIA VRAM ${nvidia_vram_gib} GiB - useful for 1B-3B models; 7B may be tight."
  elif [ "$nvidia_vram_gib" -lt 8 ]; then
    echo "GPU: NVIDIA VRAM ${nvidia_vram_gib} GiB - can try small/quantized 3B-7B models."
  elif [ "$nvidia_vram_gib" -lt 12 ]; then
    echo "GPU: NVIDIA VRAM ${nvidia_vram_gib} GiB - good for 7B quantized models."
  elif [ "$nvidia_vram_gib" -lt 24 ]; then
    echo "GPU: NVIDIA VRAM ${nvidia_vram_gib} GiB - good for 7B-13B quantized models."
  else
    echo "GPU: NVIDIA VRAM ${nvidia_vram_gib} GiB - excellent for local LLMs, including larger quantized models."
  fi
else
  echo "GPU: No NVIDIA VRAM detected by nvidia-smi. LM Studio may still run on CPU, or possibly AMD/Intel depending on support and drivers."
fi

root_free_gib="$(get_root_free_gib || true)"
if [ -n "${root_free_gib:-}" ]; then
  if [ "$root_free_gib" -lt 30 ]; then
    echo "Disk: ${root_free_gib} GiB free on / - low; model downloads may fill the disk quickly."
  elif [ "$root_free_gib" -lt 50 ]; then
    echo "Disk: ${root_free_gib} GiB free on / - enough for a few small models."
  else
    echo "Disk: ${root_free_gib} GiB free on / - good for experimenting with several models."
  fi
fi

cat <<'EOF'

Suggested starting models:
- 8-16 GB RAM or low/no VRAM: Llama 3.2 1B/3B, Qwen 2.5 3B, Phi-3 Mini, quantized Q4.
- 16-32 GB RAM or 8 GB VRAM: 7B models in Q4 quantization.
- 32+ GB RAM or 12+ GB VRAM: 7B-13B models in Q4/Q5 quantization.

If sharing results, send this script's full output.
EOF
