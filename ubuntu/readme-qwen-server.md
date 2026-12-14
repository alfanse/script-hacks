
2026-12-12 - switched to strata and the newly released qwen4 model.
strata launch

Its amazing - solved advent of code day4 in less than 10 minutes.


# configuration attempts tracker

## 1st attempt
exec ./llama-server \
    -hf unsloth/Qwen3.6-35B-A3B-MTP-GGUF:UD-Q4_K_XL \
    --gpu-layers 99 \
    --override-tensor "exps=CPU" \
    -c "65536" \
    --flash-attn on \
    --parallel 1 \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    --spec-type draft-mtp --spec-draft-n-max 2 \
    "$@"

resulted in 5GB on VRAM, lots of CPU offloading, very slow

## 2nd attempt - firfox ai recommendation for thia machine
llama-cli -m path/to/model.gguf \
  -ngl 18 \
  -c 8192 \
  -b 512 \
  -ub 512 \
  -t 16 \
  --spec-draft-n-max 0 \
  -fa

## 2026-12-12 trying out Qwen4 running on strata
Step1: install strata
```bash
curl -fsSL --connect-timeout 15 --max-time 120 https://github.com/Niko1221/Strata/releases/latest/download/install.sh -o install.sh && sh install.sh
```
downloaded to:  ~/dev/strata
model loaded to: ~/.local/share/strata/

Step 2: choose the model:

Strata Pack	File Size	How It Runs on Your Rig (12GB VRAM + 32GB RAM)	Recommendation
* Compact (Qwen4-35B-A3B-Compact.strata)	11.49 GB	Fits 100% inside your 12GB VRAM for maximum token speed, though with noticeable quality loss on complex coding/logic prompts.	Pick this if raw speed is your top priority.
8 Balanced (Qwen4-35B-A3B-Balanced.strata)	22.64 GB	Keeps active layers in your 12GB VRAM and offloads ~11GB of inactive experts to your 32GB DDR4 RAM. Retains 96.8% of original model accuracy.	Recommended for coding, reasoning, and daily use.
* Ultra (Qwen4-35B-A3B-Ultra.strata)	28.08 GB	Fits across VRAM + RAM, but leaves very little breathing room alongside Windows/Linux and the lookup table.	Skip unless you close all background apps.

Strata has model choices built in, I went for: `Qwen4-35B-A3B GSQ-RCO-IQ3_XXS`

Step 3: Important Settings for Your RX 6700

* Lookup Table (PLE-Q4.gguf vs PLE-Q8_0.gguf): Every pack requires a separate n-gram lookup table stored in system RAM (not VRAM). 
** Strata automatically picks the 11.52 GB (PLE-Q4) file for 32GB RAM systems—stick with that so your 32GB DDR4 doesn't spill over into SSD swap space.
* Keep MTP & Vision Off Initially: When prompted for optional add-ons, leave MTP (0.38 GB) and Vision (0.89 GB) disabled on your first run. 
** On a 12GB card, keeping all available VRAM free for the KV cache and active MoE experts prevents sudden speed drops.

* AMD Driver Check: Make sure your Radeon ROCm/amdgpu drivers (Linux) are up to date so Strata's RDNA 2 (gfx1031) HIP backend initializes without falling back to CPU-only mode.
```bash
# GPU and which kernel module
lspci -k | grep -EA3 'VGA|3D|Display'
0c:00.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Navi 22 [Radeon RX 6700/6700 XT/6750 XT / 6800M/6850M XT] (rev c5)
	Subsystem: XFX Limited Device 6606
	Kernel driver in use: amdgpu
	Kernel modules: amdgpu
```

list display stats on this computer
`lshw -C display`
