# LLM System Check

A small Linux system report script for checking whether a PC is suitable for running local LLMs with tools such as LM Studio.

The script does not install anything and does not require `sudo`. It prints a report covering CPU, RAM, GPU, VRAM, disk space, graphics drivers, and a simple local-LLM suitability summary.

## Quick run

```bash
curl -fsSL https://raw.githubusercontent.com/zuwasi/llm-system-check/main/llm-system-check.sh -o llm-system-check.sh
chmod +x llm-system-check.sh
./llm-system-check.sh
```

To save the output to a file:

```bash
./llm-system-check.sh | tee llm_system_report.txt
```

Then send `llm_system_report.txt` to the person helping you evaluate the machine.

## What it checks

- Linux distribution and kernel
- CPU model, architecture, core/thread count, and acceleration flags
- AVX, AVX2, AVX512, and FMA support
- Total RAM
- GPU detected by PCI
- NVIDIA driver, CUDA version, and VRAM when `nvidia-smi` is available
- AMD ROCm, OpenCL, and Vulkan availability when those tools are installed
- Root filesystem free disk space
- Loaded graphics kernel modules
- A simple suitability summary for common quantized LLM model sizes

## Optional tools for more complete reports

The script works without these, but the report is more complete if they are installed:

### Ubuntu / Debian

```bash
sudo apt update
sudo apt install -y pciutils vulkan-tools clinfo
```

### Fedora

```bash
sudo dnf install -y pciutils vulkan-tools clinfo
```

### Arch Linux

```bash
sudo pacman -S --needed pciutils vulkan-tools clinfo
```

For NVIDIA GPUs, install the official NVIDIA driver for your distribution so `nvidia-smi` works.

## General suitability guide

| Hardware | Typical local LLM suitability |
| --- | --- |
| 8 GB RAM | Small 1B-3B quantized models |
| 16 GB RAM | 3B-7B quantized models |
| 32 GB RAM | 7B-13B quantized models |
| 64 GB+ RAM | Larger quantized models |
| 4 GB VRAM | 1B-3B models |
| 8 GB VRAM | 7B quantized models |
| 12 GB VRAM | 7B-13B quantized models |
| 24 GB+ VRAM | Larger quantized models |

Good CPU signs:

- `avx2` is a good baseline for CPU inference.
- `avx512` is excellent but not required.
- No `avx2` usually means slower CPU inference or reduced compatibility.

## Privacy note

The report is intended to include hardware and driver details, not secrets. Still, review the output before sharing it publicly. It may include your Linux distribution, kernel version, CPU/GPU model, mounted disk layout, and driver versions.

## Troubleshooting

If the script was copied from Windows and Linux reports `bad interpreter`, fix line endings:

```bash
sed -i 's/\r$//' llm-system-check.sh
chmod +x llm-system-check.sh
./llm-system-check.sh
```

If you only want to check shell syntax:

```bash
bash -n llm-system-check.sh
```
