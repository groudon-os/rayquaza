// user/rayquaza/porygon/compose.asm — Porygon Wallpaper Loader, GVEC Vector Cursor, Composition & 2-Credit Scanout
// Pure Dual-Arch Kyogre Assembly (`sysv_x64` + `aapcs64`), 100% PIC, pure integer (`--no-simd`).
// Zero bytes emitted on import.

import "l0/types.asm" as typ
import "l0/mm_types.asm" as mm
import "l0/sys_types.asm" as st
import "l0/ipc_types.asm" as ipc
import "l0/dev_types.asm" as devt
import "l0/syscalls.asm" as sc
import "l0/errors.asm" as err
import "std/gfx/blit.asm" as blit
import "std/gfx/png.asm" as png
import "user/lib/system_calls.asm" as usys
import "user/lib/gfx/math.asm" as math
import "user/lib/gfx/color.asm" as color
import "user/lib/gfx/surface.asm" as surface
import "user/lib/gfx/blur_shadow.asm" as effects
import "user/lib/gfx/vector.asm" as vector
import "user/lib/rayquaza/protocol.asm" as proto
import "user/rayquaza/porygon/state.asm" as pstate

if_arch x86
    bits 64
end

// ============================================================================
// Constants
// ============================================================================

BLUR_SCRATCH_PX        = 8192       // 32 KiB scratch row (covers up to 8K displays)
CURSOR_SCRATCH_BYTES   = 524288     // 512 KiB temporary VMO for GVEC cursor rasterization
CURSOR_CACHE_SLOTS     = 8          // Up to 8 cached cursor sprites at live scale_q16
RETRY_DELAY_NS         = 8000000    // 8 ms retry timer on ERR_AGAIN backpressure

// ============================================================================
// Machine-Checked Routine Contracts
// ============================================================================

contract grd1_find
    inputs    abi.arg0
    outputs   abi.ret0, abi.ret1
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 64
    stack_net 0
end

contract decode_png_to_wallpaper
    inputs    abi.arg0, abi.arg1
    outputs   abi.ret0
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 800
    stack_net 0
end

contract fill_fallback_wallpaper
    inputs    none
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 256
    stack_net 0
end

contract load_wallpaper_for_theme
    inputs    none
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 832
    stack_net 0
end

contract load_custom_wallpaper
    inputs    abi.arg0, abi.arg1
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 896
    stack_net 0
end

contract cursor_meta_lookup
    inputs    abi.arg0
    outputs   abi.ret0, abi.ret1
    clobbers  abi.arg0, abi.t0, flags
    stack_max 0
    stack_net 0
end

contract cursor_hotspot_pt
    inputs    abi.arg0
    outputs   abi.ret0, abi.ret1
    clobbers  abi.arg0, abi.t0, abi.t1, flags
    stack_max 0
    stack_net 0
end

contract draw_fallback_cursor
    inputs    abi.arg0, abi.arg1, abi.arg2
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 256
    stack_net 0
end

contract ensure_cursor_rendered
    inputs    abi.arg0
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 6656
    stack_net 0
end

contract render_cursor_bitmap
    inputs    none
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 6784
    stack_net 0
end

contract draw_snap_preview
    inputs    abi.arg0
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 640
    stack_net 0
end

contract draw_alttab_overlay
    inputs    abi.arg0
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 1408
    stack_net 0
end

contract apply_night_light_rect
    inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 128
    stack_net 0
end

contract restore_wallpaper_rect
    inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.t0, abi.t1, flags
    stack_max 96
    stack_net 0
end

contract composite_surface_slot
    inputs    abi.arg0, abi.arg1
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 1152
    stack_net 0
end

contract composite_overview
    inputs    abi.arg0
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 1280
    stack_net 0
end

contract composite_dirty_rect
    inputs    abi.arg0
    outputs   none
    clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
    stack_max 2048
    stack_net 0
end

if_arch x86
    contract flush_client_frame_events
        inputs    none
        outputs   none
        clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
        stack_max 384
        stack_net 0
    end

    contract compose_and_present
        inputs    none
        outputs   none
        clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.ret0, abi.ret1, abi.t0, abi.t1, flags
        stack_max 7168
        stack_net 0
    end
elseif_arch aarch64
    contract flush_client_frame_events
        inputs    none
        outputs   none
        clobbers  x0, x1, x2, x3, x4, x5, x6, x7, x8, x9, x10, x11, x12, flags
        stack_max 384
        stack_net 0
    end

    contract compose_and_present
        inputs    none
        outputs   none
        clobbers  x0, x1, x2, x3, x4, x5, x6, x7, x8, x9, x10, x11, x12, flags
        stack_max 7168
        stack_net 0
    end
end

// ============================================================================
// Read-Only Strings & BSS Scratch Buffers
// ============================================================================

region rodata, align=8
    name_wp_light:        byte "default_light.png", 0
    name_wp_dark:         byte "default_dark.png", 0
    name_full_icons_gvp:  byte "icons.gvp", 0
    name_icons_gvp:       byte "core_icons.gvp", 0

    name_cur_default:     byte "cursor-default", 0
    name_cur_pointer:     byte "cursor-pointer", 0
    name_cur_text:        byte "cursor-text", 0
    name_cur_move:        byte "cursor-move", 0
    name_cur_ew:          byte "cursor-ew-resize", 0
    name_cur_ns:          byte "cursor-ns-resize", 0
    name_cur_nwse:        byte "cursor-nwse-resize", 0
    name_cur_nesw:        byte "cursor-nesw-resize", 0
    name_cur_grab:        byte "cursor-grab", 0
    name_cur_grabbing:    byte "cursor-grabbing", 0
    name_cur_crosshair:   byte "cursor-crosshair", 0
    name_cur_copy:        byte "cursor-copy", 0
    name_cur_not_allowed: byte "cursor-not-allowed", 0
    name_cur_wait:        byte "cursor-wait", 0

    // Logical 24pt hotspot (hx, hy) pairs for CURSOR_DEFAULT (0) .. CURSOR_WAIT (13)
    cursor_hot_tbl:
        byte  0,  0     // 0:  CURSOR_DEFAULT
        byte  6,  2     // 1:  CURSOR_POINTER
        byte 12, 12     // 2:  CURSOR_TEXT
        byte 12, 12     // 3:  CURSOR_MOVE
        byte 12, 12     // 4:  CURSOR_EW_RESIZE
        byte 12, 12     // 5:  CURSOR_NS_RESIZE
        byte 12, 12     // 6:  CURSOR_NWSE_RESIZE
        byte 12, 12     // 7:  CURSOR_NESW_RESIZE
        byte 12, 12     // 8:  CURSOR_GRAB
        byte 12, 12     // 9:  CURSOR_GRABBING
        byte 12, 12     // 10: CURSOR_CROSSHAIR
        byte  0,  0     // 11: CURSOR_COPY
        byte 12, 12     // 12: CURSOR_NOT_ALLOWED
        byte 12, 12     // 13: CURSOR_WAIT

    str_cur_log_pfx:      byte "[porygon] cursor=", 0
    str_cur_nl:           byte "\n", 0
end

region bss, nobits, align=16
    cursor_cache_kinds:   reserve u32[CURSOR_CACHE_SLOTS]
    cursor_cache_next:    reserve u32
    cursor_cache_pixels:  reserve u32[CURSOR_CACHE_SLOTS * pstate.CURSOR_MAX_PX * pstate.CURSOR_MAX_PX]
    blur_scratch:         reserve u32[BLUR_SCRATCH_PX]
    z_order_list:         reserve u32[pstate.MAX_SURFACES]
    present_rects:        reserve u8[(pstate.MAX_DIRTY_RECTS + 4) * devt.RectU32.SIZE]
    present_req:          reserve u8[devt.PresentReq.SIZE]
    present_sqe:          reserve u8[ipc.IoSubmitEntry.SIZE]
end

// ============================================================================
// Executable Implementation
// ============================================================================

region text, align=16

    // grd1_find(name_cstr) -> (ret0=data_ptr, ret1=data_size) or (0, 0)
    align 4
    grd1_find:
        do
            let in_nm @ abi.arg0, nm @ abi.arg5, ava @ abi.arg1, ecnt @ abi.arg2, idx @ abi.arg3, ent @ abi.arg4
            let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1
            nm := in_nm
            addr @t0, pstate.comp
            t1:32 = mem32[t0 + pstate.CompositorState.has_assets]
            if t1:32 == 0 then
                r0 = 0
                r1 = 0
                ret
            end
            ava = mem64[t0 + pstate.CompositorState.assets_va]
            if ava == 0 then
                r0 = 0
                r1 = 0
                ret
            end
            ecnt:32 = mem32[ava + st.Grd1Header.entry_count]
            idx = 0
            while idx <u ecnt do
                ent := idx
                movi @t0, st.Grd1Entry.SIZE
                ent *= t0
                ent += st.Grd1Header.SIZE
                ent += ava
                // Compare name up to 32 bytes
                t0 = 0
                while t0 <u 32 do
                    t1 = mem8[ent + t0]
                    r0 = mem8[nm + t0]
                    if t1 ~= r0 then
                        goto .next_e
                    end
                    if t1 == 0 then
                        t0 = mem64[ent + st.Grd1Entry.data_off]
                        nm = mem64[ent + st.Grd1Entry.data_size]
                        // Bounds check against assets_bytes
                        addr @idx, pstate.comp
                        t1 = mem64[idx + pstate.CompositorState.assets_bytes]
                        if t0 >u t1 then
                            r0 = 0
                            r1 = 0
                            ret
                        end
                        t1 -= t0
                        if nm >u t1 then
                            r0 = 0
                            r1 = 0
                            ret
                        end
                        t0 += ava
                        r0 := t0
                        r1 := nm
                        ret
                    end
                    t0 += 1
                end
            .next_e:
                idx += 1
            end
            r0 = 0
            r1 = 0
            ret
        end

    // decode_png_to_wallpaper(png_ptr, png_len) -> ret0 = 1 ok, 0 failed
    align 4
    decode_png_to_wallpaper:
        do
            let png_p @ abi.s0, png_l @ abi.s1, rgba_vmo @ abi.s2, rgba_va @ abi.s3, scr_vmo @ abi.s4, scr_va @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1

            if a0 == 0 then
                r0 = 0
                ret
            end
            if a1 <u 33 then
                r0 = 0
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(rgba_sz: u64, scr_sz: u64, img_w: u64, img_h: u64, scr_w: u64, scr_h: u64, dst_y: u64, dst_x: u64, src_y: u64, ok: u64, crop_x: u64, crop_y: u64, step_x: u64, step_y: u64, row0: u64, row1: u64, fy: u64, ify: u64, acc_y: u64, dst_row: u64, img_w_m1: u64, pinfo: u8[png.PngInfo.SIZE + 4], pscr: u8[png.PngScratch.SIZE]), align 16
                png_p := a0
                png_l := a1
                rgba_vmo = 0
                rgba_va = 0
                scr_vmo = 0
                scr_va = 0
                t0 = 0
                mem64[stack + frame.rgba_sz] = t0
                mem64[stack + frame.scr_sz] = t0
                mem64[stack + frame.ok] = t0

                // Verify PNG signature bytes 0..3 == 0x89 'P' 'N' 'G'
                t0 = mem8[png_p + 0]
                if t0 ~= 0x89 then
                    goto .cleanup
                end
                t0 = mem8[png_p + 1]
                if t0 ~= 'P' then
                    goto .cleanup
                end
                t0 = mem8[png_p + 2]
                if t0 ~= 'N' then
                    goto .cleanup
                end
                t0 = mem8[png_p + 3]
                if t0 ~= 'G' then
                    goto .cleanup
                end

                // Parse big-endian IHDR width (off 16) and height (off 20)
                t0 = mem8[png_p + 16]
                t0 <<= 24
                t1 = mem8[png_p + 17]
                t1 <<= 16
                t0 |= t1
                t1 = mem8[png_p + 18]
                t1 <<= 8
                t0 |= t1
                t1 = mem8[png_p + 19]
                t0 |= t1
                mem64[stack + frame.img_w] = t0

                a0 = mem8[png_p + 20]
                a0 <<= 24
                t1 = mem8[png_p + 21]
                t1 <<= 16
                a0 |= t1
                t1 = mem8[png_p + 22]
                t1 <<= 8
                a0 |= t1
                t1 = mem8[png_p + 23]
                a0 |= t1
                mem64[stack + frame.img_h] = a0

                if t0 == 0 then
                    goto .cleanup
                end
                if a0 == 0 then
                    goto .cleanup
                end
                movi @t1, png.PNG_MAX_DIM
                if t0 >u t1 then
                    goto .cleanup
                end
                if a0 >u t1 then
                    goto .cleanup
                end

                // rgba_sz = align_up(w * h * 4, 4096)
                t1 := t0
                t1 *= a0
                t1 <<= 2
                t1 += 4095
                movi @a1, typ.PAGE_MASK
                t1 &= a1
                mem64[stack + frame.rgba_sz] = t1

                // scr_sz = align_up(9216 + h * (1 + w * 4) + png_len + 65536, 4096)
                a1 := t0
                a1 <<= 2
                a1 += 1
                a1 *= a0
                movi @t0, 75776
                a1 += t0
                a1 += png_l
                a1 += 4095
                movi @t0, typ.PAGE_MASK
                a1 &= t0
                mem64[stack + frame.scr_sz] = a1

                // Allocate temporary RGBA VmObj & map RW
                a0 = sc.SYS_VMOBJ_CREATE
                movi @a1, pstate.HANDLE_SELF_JOB
                a2 = mem64[stack + frame.rgba_sz]
                a3 = 0
                a4 = 0
                a5 = 0
                invoke usys.u_syscall5
                if r1 ~= err.OK then
                    goto .cleanup
                end
                rgba_vmo := r0

                movi @a0, pstate.HANDLE_SELF_SPACE
                a1 = 0
                a2 := rgba_vmo
                a3 = 0
                a4 = mem64[stack + frame.rgba_sz]
                a5 = mm.VM_PROT_READ | mm.VM_PROT_WRITE
                invoke usys.u_sys_vm_map
                if r1 ~= err.OK then
                    goto .cleanup
                end
                rgba_va := r0

                // Allocate temporary PNG scratch VmObj & map RW
                a0 = sc.SYS_VMOBJ_CREATE
                movi @a1, pstate.HANDLE_SELF_JOB
                a2 = mem64[stack + frame.scr_sz]
                a3 = 0
                a4 = 0
                a5 = 0
                invoke usys.u_syscall5
                if r1 ~= err.OK then
                    goto .cleanup
                end
                scr_vmo := r0

                movi @a0, pstate.HANDLE_SELF_SPACE
                a1 = 0
                a2 := scr_vmo
                a3 = 0
                a4 = mem64[stack + frame.scr_sz]
                a5 = mm.VM_PROT_READ | mm.VM_PROT_WRITE
                invoke usys.u_sys_vm_map
                if r1 ~= err.OK then
                    goto .cleanup
                end
                scr_va := r0

                // Populate PngScratch and decode PNG into rgba_va
                addr_stack @t0, frame.pscr
                mem64[t0 + png.PngScratch.buf] = scr_va
                t1 = mem64[stack + frame.scr_sz]
                mem64[t0 + png.PngScratch.cap] = t1

                a0 := png_p
                a1 := png_l
                a2 := rgba_va
                a3 = mem64[stack + frame.rgba_sz]
                addr_stack @a4, frame.pinfo
                addr_stack @a5, frame.pscr
                invoke png.png_decode
                if r0 == 0 then
                    goto .cleanup
                end

                // Aspect-preserving Cover/Zoom center-crop + 2x2 integer bilinear RGBA -> ARGB8888
                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.screen_w]
                a1:32 = mem32[t0 + pstate.CompositorState.screen_h]
                mem64[stack + frame.scr_w] = a0
                mem64[stack + frame.scr_h] = a1

                addr_stack @t0, frame.pinfo
                a0:32 = mem32[t0 + png.PngInfo.width]
                a1:32 = mem32[t0 + png.PngInfo.height]
                mem64[stack + frame.img_w] = a0
                mem64[stack + frame.img_h] = a1
                if a0 >u 0 then
                    t1 := a0
                    t1 -= 1
                else
                    t1 = 0
                end
                mem64[stack + frame.img_w_m1] = t1

                // Compare img_w * scr_h vs scr_w * img_h for Cover crop
                a2 = mem64[stack + frame.img_w]
                a3 = mem64[stack + frame.scr_h]
                a2 *= a3                        // img_w * scr_h
                a4 = mem64[stack + frame.scr_w]
                a5 = mem64[stack + frame.img_h]
                a4 *= a5                        // scr_w * img_h
                if a2 >u a4 then
                    // Source wider than screen (e.g. 16:9 on 4:3): keep full height, crop width centered
                    a0 := a4                    // img_h * scr_w
                    a1 = mem64[stack + frame.scr_h]
                    invoke math.divide_unsigned_64
                    if r0 == 0 then
                        r0 = 1
                    end
                    a2 = mem64[stack + frame.img_w]
                    if r0 >u a2 then
                        r0 := a2
                    end
                    // crop_x = (img_w - crop_w) >> 1
                    t0 := a2
                    t0 -= r0
                    t0 >>= 1
                    t0 <<= 16
                    mem64[stack + frame.crop_x] = t0
                    t0 = 0
                    mem64[stack + frame.crop_y] = t0
                    // step_x = (crop_w << 16) / scr_w
                    a0 := r0
                    a0 <<= 16
                    a1 = mem64[stack + frame.scr_w]
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.step_x] = r0
                    // step_y = (img_h << 16) / scr_h
                    a0 = mem64[stack + frame.img_h]
                    a0 <<= 16
                    a1 = mem64[stack + frame.scr_h]
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.step_y] = r0
                else
                    // Source taller or equal aspect ratio: keep full width, crop height centered
                    a0 := a2                    // img_w * scr_h
                    a1 = mem64[stack + frame.scr_w]
                    invoke math.divide_unsigned_64
                    if r0 == 0 then
                        r0 = 1
                    end
                    a2 = mem64[stack + frame.img_h]
                    if r0 >u a2 then
                        r0 := a2
                    end
                    // crop_y = (img_h - crop_h) >> 1
                    t0 = 0
                    mem64[stack + frame.crop_x] = t0
                    t0 := a2
                    t0 -= r0
                    t0 >>= 1
                    t0 <<= 16
                    mem64[stack + frame.crop_y] = t0
                    // step_x = (img_w << 16) / scr_w
                    a0 = mem64[stack + frame.img_w]
                    a0 <<= 16
                    a1 = mem64[stack + frame.scr_w]
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.step_x] = r0
                    // step_y = (crop_h << 16) / scr_h
                    a0 := r0
                    a0 <<= 16
                    a1 = mem64[stack + frame.scr_h]
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.step_y] = r0
                end

                t0 = mem64[stack + frame.crop_y]
                mem64[stack + frame.acc_y] = t0
                t0 = 0
                mem64[stack + frame.dst_y] = t0
                t1 = mem64[stack + frame.scr_h]
                while t0 <u t1 do
                    // sy = acc_y >> 16, fy = (acc_y >> 8) & 0xFF, ify = 256 - fy
                    a0 = mem64[stack + frame.acc_y]
                    a1 := a0
                    a1 >>= 16                   // sy
                    a2 = mem64[stack + frame.img_h]
                    if a2 >u 0 then
                        a2 -= 1
                    end
                    if a1 >u a2 then
                        a1 := a2
                    end
                    a3 := a1
                    a3 += 1
                    if a3 >u a2 then
                        a3 := a2
                    end                         // sy1 = min(sy + 1, img_h - 1)
                    a0 >>= 8
                    a0 &= 0xFF
                    mem64[stack + frame.fy] = a0
                    a4 = 256
                    a4 -= a0
                    mem64[stack + frame.ify] = a4

                    // row0 = rgba_va + sy * img_w * 4, row1 = rgba_va + sy1 * img_w * 4
                    a5 = mem64[stack + frame.img_w]
                    a1 *= a5
                    a1 <<= 2
                    a1 += rgba_va
                    mem64[stack + frame.row0] = a1
                    a3 *= a5
                    a3 <<= 2
                    a3 += rgba_va
                    mem64[stack + frame.row1] = a3

                    // dst_row = wallpaper_va + dst_y * scr_w * 4
                    addr @a2, pstate.comp
                    a3 = mem64[a2 + pstate.CompositorState.wallpaper_va]
                    a4 = mem64[stack + frame.dst_y]
                    a5 = mem64[stack + frame.scr_w]
                    a4 *= a5
                    a4 <<= 2
                    a3 += a4
                    mem64[stack + frame.dst_row] = a3

                    a5 = mem64[stack + frame.crop_x]   // acc_x_q16
                    a2 = 0                             // dx
                    mem64[stack + frame.dst_x] = a2
                    a1 = mem64[stack + frame.scr_w]
                    while a2 <u a1 do
                        // sx = acc_x >> 16, sx1 = min(sx + 1, img_w - 1)
                        t0 := a5
                        t0 >>= 16
                        a0 = mem64[stack + frame.img_w_m1]
                        if t0 >u a0 then
                            t0 := a0
                        end
                        t1 := t0
                        t1 += 1
                        if t1 >u a0 then
                            t1 := a0
                        end
                        t0 <<= 2                       // off0 = sx * 4
                        t1 <<= 2                       // off1 = sx1 * 4

                        // fx = (acc_x >> 8) & 0xFF, ifx = 256 - fx
                        a3 := a5
                        a3 >>= 8
                        a3 &= 0xFF                     // fx
                        a4 = 256
                        a4 -= a3                       // ifx

                        // Save acc_x in src_y local; load 4 RGBA u32 corners (little-endian: R=0..7, G=8..15, B=16..23)
                        mem64[stack + frame.src_y] = a5

                        // ---- Red channel (byte 0) ----
                        a0 = mem64[stack + frame.row0]
                        a1:32 = mem32[a0 + t0]
                        a1 &= 0xFF
                        a1 *= a4
                        a5:32 = mem32[a0 + t1]
                        a5 &= 0xFF
                        a5 *= a3
                        a1 += a5
                        a1 >>= 8                       // r_top
                        a5 = mem64[stack + frame.ify]
                        a1 *= a5

                        a0 = mem64[stack + frame.row1]
                        a5:32 = mem32[a0 + t0]
                        a5 &= 0xFF
                        a5 *= a4
                        a2:32 = mem32[a0 + t1]
                        a2 &= 0xFF
                        a2 *= a3
                        a5 += a2
                        a5 >>= 8                       // r_bot
                        a2 = mem64[stack + frame.fy]
                        a5 *= a2
                        a1 += a5
                        a1 >>= 8
                        a1 <<= 16
                        movi @a2, 0xFF000000
                        a1 |= a2                       // packed = 0xFFRR0000

                        // ---- Green channel (byte 1) ----
                        a0 = mem64[stack + frame.row0]
                        a2:32 = mem32[a0 + t0]
                        a2 >>= 8
                        a2 &= 0xFF
                        a2 *= a4
                        a5:32 = mem32[a0 + t1]
                        a5 >>= 8
                        a5 &= 0xFF
                        a5 *= a3
                        a2 += a5
                        a2 >>= 8                       // g_top
                        a5 = mem64[stack + frame.ify]
                        a2 *= a5

                        a0 = mem64[stack + frame.row1]
                        a5:32 = mem32[a0 + t0]
                        a5 >>= 8
                        a5 &= 0xFF
                        a5 *= a4
                        a0:32 = mem32[a0 + t1]
                        a0 >>= 8
                        a0 &= 0xFF
                        a0 *= a3
                        a5 += a0
                        a5 >>= 8                       // g_bot
                        a0 = mem64[stack + frame.fy]
                        a5 *= a0
                        a2 += a5
                        a2 >>= 8
                        a2 <<= 8
                        a1 |= a2                       // packed |= GG00

                        // ---- Blue channel (byte 2) ----
                        a0 = mem64[stack + frame.row0]
                        a2:32 = mem32[a0 + t0]
                        a2 >>= 16
                        a2 &= 0xFF
                        a2 *= a4
                        a5:32 = mem32[a0 + t1]
                        a5 >>= 16
                        a5 &= 0xFF
                        a5 *= a3
                        a2 += a5
                        a2 >>= 8                       // b_top
                        a5 = mem64[stack + frame.ify]
                        a2 *= a5

                        a0 = mem64[stack + frame.row1]
                        a5:32 = mem32[a0 + t0]
                        a5 >>= 16
                        a5 &= 0xFF
                        a5 *= a4
                        a0:32 = mem32[a0 + t1]
                        a0 >>= 16
                        a0 &= 0xFF
                        a0 *= a3
                        a5 += a0
                        a5 >>= 8                       // b_bot
                        a0 = mem64[stack + frame.fy]
                        a5 *= a0
                        a2 += a5
                        a2 >>= 8
                        a1 |= a2                       // packed = 0xFFRRGGBB

                        a0 = mem64[stack + frame.dst_row]
                        a2 = mem64[stack + frame.dst_x]
                        mem32[a0 + a2 * 4] = a1:32

                        a5 = mem64[stack + frame.src_y]
                        a0 = mem64[stack + frame.step_x]
                        a5 += a0
                        a2 += 1
                        mem64[stack + frame.dst_x] = a2
                        a1 = mem64[stack + frame.scr_w]
                    end

                    t0 = mem64[stack + frame.acc_y]
                    t1 = mem64[stack + frame.step_y]
                    t0 += t1
                    mem64[stack + frame.acc_y] = t0
                    t0 = mem64[stack + frame.dst_y]
                    t0 += 1
                    mem64[stack + frame.dst_y] = t0
                    t1 = mem64[stack + frame.scr_h]
                end

                t0 = 1
                mem64[stack + frame.ok] = t0

            .cleanup:
                a0 := scr_vmo
                a1 := scr_va
                a2 = mem64[stack + frame.scr_sz]
                invoke pstate.unmap_and_close_vmo

                a0 := rgba_vmo
                a1 := rgba_va
                a2 = mem64[stack + frame.rgba_sz]
                invoke pstate.unmap_and_close_vmo

                r0 = mem64[stack + frame.ok]
            end
            ret
        end

    // fill_fallback_wallpaper() — crisp elementary-inspired vertical gradient
    align 4
    fill_fallback_wallpaper:
        do
            let sw @ abi.s0, sh @ abi.s1
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let t0 @ abi.t0, t1 @ abi.t1
            frame save abi.lr, abi.s0, abi.s1, locals(surf: u8[blit.BlitSurface.SIZE]), align 16
                addr @t0, pstate.comp
                sw:32 = mem32[t0 + pstate.CompositorState.screen_w]
                sh:32 = mem32[t0 + pstate.CompositorState.screen_h]
                addr_stack @a0, frame.surf
                a1 = mem64[t0 + pstate.CompositorState.wallpaper_va]
                a2 := sw
                a3 := sh
                a4 := sw
                invoke blit.blit_surface_init

                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.theme]
                if t1:32 == color.THEME_DARK then
                    movi @a4, 0xFF0F172A
                    movi @a5, 0xFF1E293B
                else
                    movi @a4, 0xFF2B6CB0
                    movi @a5, 0xFF90CDF4
                end
                addr_stack @a0, frame.surf
                a1 = 0
                a2 = 0
                a3 := sw
                a3 <<= 16
                a3 |= sh
                invoke blit.vgrad_rect
            end
            ret
        end

    // load_wallpaper_for_theme() — decodes default_light.png / default_dark.png or gradient fallback
    align 4
    load_wallpaper_for_theme:
        do
            let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0
            frame save abi.lr, align 16
                addr @t0, pstate.comp
                t0:32 = mem32[t0 + pstate.CompositorState.theme]
                if t0:32 == color.THEME_DARK then
                    addr @a0, name_wp_dark
                else
                    addr @a0, name_wp_light
                end
                invoke grd1_find
                if r0 ~= 0 then
                    a0 := r0
                    a1 := r1
                    invoke decode_png_to_wallpaper
                    if r0 ~= 0 then
                        goto .done
                    end
                end
                invoke fill_fallback_wallpaper
            .done:
            end
            ret
        end

    // load_custom_wallpaper(vmo_h, png_bytes) — maps RO PNG VmObj, decodes to wallpaper_va, unmaps & closes
    align 4
    load_custom_wallpaper:
        do
            let vh @ abi.s0, plen @ abi.s1, mbytes @ abi.s2, va @ abi.s3
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0
            if a0 == 0 then
                ret
            end
            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
                vh := a0
                plen := a1
                va = 0
                mbytes = 0
                if plen <u 33 then
                    goto .done
                end
                movi @t0, 16777216          // 16 MiB sanity cap
                if plen >u t0 then
                    goto .done
                end
                mbytes := plen
                mbytes += 4095
                movi @t0, typ.PAGE_MASK
                mbytes &= t0

                movi @a0, pstate.HANDLE_SELF_SPACE
                a1 = 0
                a2 := vh
                a3 = 0
                a4 := mbytes
                a5 = mm.VM_PROT_READ
                invoke usys.u_sys_vm_map
                if r1 ~= err.OK then
                    goto .done
                end
                va := r0

                a0 := va
                a1 := plen
                invoke decode_png_to_wallpaper
                if r0 ~= 0 then
                    invoke pstate.mark_full_repaint
                end
            .done:
                a0 := vh
                a1 := va
                a2 := mbytes
                invoke pstate.unmap_and_close_vmo
            end
            ret
        end

    // cursor_meta_lookup(kind: u32) -> (ret0=name_ptr, ret1=name_len)
    align 4
    cursor_meta_lookup:
        do
            let k @ abi.arg0, r0 @ abi.ret0, r1 @ abi.ret1
            if k == proto.CURSOR_POINTER then
                addr @r0, name_cur_pointer
                r1 = 14
            elseif k == proto.CURSOR_TEXT then
                addr @r0, name_cur_text
                r1 = 11
            elseif k == proto.CURSOR_MOVE then
                addr @r0, name_cur_move
                r1 = 11
            elseif k == proto.CURSOR_EW_RESIZE then
                addr @r0, name_cur_ew
                r1 = 16
            elseif k == proto.CURSOR_NS_RESIZE then
                addr @r0, name_cur_ns
                r1 = 16
            elseif k == proto.CURSOR_NWSE_RESIZE then
                addr @r0, name_cur_nwse
                r1 = 18
            elseif k == proto.CURSOR_NESW_RESIZE then
                addr @r0, name_cur_nesw
                r1 = 18
            elseif k == proto.CURSOR_GRAB then
                addr @r0, name_cur_grab
                r1 = 11
            elseif k == proto.CURSOR_GRABBING then
                addr @r0, name_cur_grabbing
                r1 = 15
            elseif k == proto.CURSOR_CROSSHAIR then
                addr @r0, name_cur_crosshair
                r1 = 16
            elseif k == proto.CURSOR_COPY then
                addr @r0, name_cur_copy
                r1 = 11
            elseif k == proto.CURSOR_NOT_ALLOWED then
                addr @r0, name_cur_not_allowed
                r1 = 18
            elseif k == proto.CURSOR_WAIT then
                addr @r0, name_cur_wait
                r1 = 11
            else
                addr @r0, name_cur_default
                r1 = 14
            end
            ret
        end

    // cursor_hotspot_pt(kind: u32) -> (ret0=hx_pt, ret1=hy_pt)
    align 4
    cursor_hotspot_pt:
        do
            let k @ abi.arg0, r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1
            if k >=u pstate.CURSOR_KIND_COUNT then
                k = proto.CURSOR_DEFAULT
            end
            t1 := k
            t1 <<= 1
            addr @t0, cursor_hot_tbl
            t0 += t1
            r0 = mem8[t0 + 0]
            r1 = mem8[t0 + 1]
            ret
        end

    // draw_fallback_cursor(cpx: u32, kind: u32, dst_pixels: *u32)
    // Crisp geometric cursor sprites scaled to cpx when a .gvec icon isn't in the boot pack.
    align 4
    draw_fallback_cursor:
        do
            let cpx @ abi.s0, kind @ abi.s1, dst @ abi.s2, y @ abi.s3, x @ abi.s4, half @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, t0 @ abi.t0, t1 @ abi.t1
            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, align 16
                cpx := a0
                kind := a1
                dst := a2
                half := cpx
                half >>= 1

                if kind == proto.CURSOR_EW_RESIZE then
                    // Horizontal double-arrow bar centered at y = half
                    y = 0
                    while y <u cpx do
                        t0 := y
                        if t0 >=u half then
                            t0 -= half
                        else
                            t1 := half
                            t1 -= t0
                            t0 := t1
                        end
                        if t0 <=u 5 then
                            a0 := y
                            movi @t1, pstate.CURSOR_MAX_PX
                            a0 *= t1
                            a0 <<= 2
                            a0 += dst
                            x = 2
                            a1 := cpx
                            a1 -= 2
                            while x <u a1 do
                                a2 = 0
                                if t0 <=u 1 then
                                    a2 = 1
                                else
                                    // Arrowheads at left/right ends
                                    a3 := x
                                    a3 -= 2
                                    if a3 <u 6 then
                                        if t0 <=u a3 then
                                            a2 = 1
                                        end
                                    end
                                    a3 := a1
                                    a3 -= 1
                                    a3 -= x
                                    if a3 <u 6 then
                                        if t0 <=u a3 then
                                            a2 = 1
                                        end
                                    end
                                end
                                if a2 ~= 0 then
                                    movi @t1, 0xFFFFFFFF
                                    if t0 == 1 then
                                        movi @t1, 0xFF101010
                                    elseif x == 2 then
                                        movi @t1, 0xFF101010
                                    end
                                    mem32[a0 + x * 4] = t1:32
                                end
                                x += 1
                            end
                        end
                        y += 1
                    end
                    goto .done
                elseif kind == proto.CURSOR_NS_RESIZE then
                    // Vertical double-arrow bar centered at x = half
                    y = 2
                    a1 := cpx
                    a1 -= 2
                    while y <u a1 do
                        a0 := y
                        movi @t1, pstate.CURSOR_MAX_PX
                        a0 *= t1
                        a0 <<= 2
                        a0 += dst
                        x = 0
                        while x <u cpx do
                            t0 := x
                            if t0 >=u half then
                                t0 -= half
                            else
                                t1 := half
                                t1 -= t0
                                t0 := t1
                            end
                            a2 = 0
                            if t0 <=u 1 then
                                a2 = 1
                            elseif t0 <=u 5 then
                                a3 := y
                                a3 -= 2
                                if a3 <u 6 then
                                    if t0 <=u a3 then
                                        a2 = 1
                                    end
                                end
                                a3 := a1
                                a3 -= 1
                                a3 -= y
                                if a3 <u 6 then
                                    if t0 <=u a3 then
                                        a2 = 1
                                    end
                                end
                            end
                            if a2 ~= 0 then
                                movi @t1, 0xFFFFFFFF
                                if t0 == 1 then
                                    movi @t1, 0xFF101010
                                end
                                mem32[a0 + x * 4] = t1:32
                            end
                            x += 1
                        end
                        y += 1
                    end
                    goto .done
                elseif kind == proto.CURSOR_TEXT then
                    // Crisp I-beam centered at x = half
                    y = 3
                    a1 := cpx
                    a1 -= 3
                    while y <u a1 do
                        a0 := y
                        movi @t1, pstate.CURSOR_MAX_PX
                        a0 *= t1
                        a0 <<= 2
                        a0 += dst
                        x = 0
                        while x <u cpx do
                            t0 := x
                            if t0 >=u half then
                                t0 -= half
                            else
                                t1 := half
                                t1 -= t0
                                t0 := t1
                            end
                            a2 = 0
                            if t0 <=u 1 then
                                a2 = 1
                            elseif y <=u 4 then
                                if t0 <=u 4 then
                                    a2 = 1
                                end
                            else
                                a3 := a1
                                a3 -= 2
                                if y >=u a3 then
                                    if t0 <=u 4 then
                                        a2 = 1
                                    end
                                end
                            end
                            if a2 ~= 0 then
                                movi @t1, 0xFF101010
                                if t0 == 0 then
                                    movi @t1, 0xFFFFFFFF
                                end
                                mem32[a0 + x * 4] = t1:32
                            end
                            x += 1
                        end
                        y += 1
                    end
                    goto .done
                elseif kind == proto.CURSOR_CROSSHAIR then
                    // Centered crosshair (+)
                    y = 2
                    a1 := cpx
                    a1 -= 2
                    while y <u a1 do
                        a0 := y
                        movi @t1, pstate.CURSOR_MAX_PX
                        a0 *= t1
                        a0 <<= 2
                        a0 += dst
                        t0 := y
                        if t0 >=u half then
                            t0 -= half
                        else
                            t1 := half
                            t1 -= t0
                            t0 := t1
                        end
                        x = 2
                        while x <u a1 do
                            a2 := x
                            if a2 >=u half then
                                a2 -= half
                            else
                                t1 := half
                                t1 -= a2
                                a2 := t1
                            end
                            if t0 <=u 1 then
                                movi @t1, 0xFF101010
                                if t0 == 0 then
                                    movi @t1, 0xFFFFFFFF
                                end
                                mem32[a0 + x * 4] = t1:32
                            elseif a2 <=u 1 then
                                movi @t1, 0xFF101010
                                if a2 == 0 then
                                    movi @t1, 0xFFFFFFFF
                                end
                                mem32[a0 + x * 4] = t1:32
                            end
                            x += 1
                        end
                        y += 1
                    end
                    goto .done
                elseif kind == proto.CURSOR_NOT_ALLOWED then
                    // Red circle-slash badge centered at (half, half)
                    y = 2
                    a1 := cpx
                    a1 -= 2
                    while y <u a1 do
                        a0 := y
                        movi @t1, pstate.CURSOR_MAX_PX
                        a0 *= t1
                        a0 <<= 2
                        a0 += dst
                        x = 2
                        while x <u a1 do
                            t0 := x
                            t0 -= half
                            t0 *= t0
                            t1 := y
                            t1 -= half
                            t1 *= t1
                            t0 += t1
                            a2 := half
                            a2 -= 3
                            a2 *= a2
                            a3 := half
                            a3 -= 6
                            a3 *= a3
                            if t0 <=u a2 then
                                if t0 >=u a3 then
                                    movi @t1, 0xFFED5353
                                    mem32[a0 + x * 4] = t1:32
                                else
                                    // Diagonal slash x == y (+/- 1)
                                    t0 := x
                                    if t0 >=u y then
                                        t0 -= y
                                    else
                                        t1 := y
                                        t1 -= t0
                                        t0 := t1
                                    end
                                    if t0 <=u 1 then
                                        movi @t1, 0xFFED5353
                                        mem32[a0 + x * 4] = t1:32
                                    end
                                end
                            end
                            x += 1
                        end
                        y += 1
                    end
                    goto .done
                end

                // Default / pointer / grabbing / copy / diagonal resize / wait: crisp outlined arrow + kind accent badge
                y = 0
                while y <u cpx do
                    t0 = 3
                    a0 := cpx
                    a0 *= t0
                    a0 >>= 2
                    if y <=u a0 then
                        a1 := y
                        a1 *= t0
                        a1 >>= 2
                        if a1 >=u cpx then
                            a1 := cpx
                            a1 -= 1
                        end
                        a2 := y
                        movi @t0, pstate.CURSOR_MAX_PX
                        a2 *= t0
                        a2 <<= 2
                        a2 += dst

                        x = 0
                        while x <=u a1 do
                            movi @t1, 0xFFFFFFFF
                            if kind == proto.CURSOR_GRABBING then
                                movi @t1, 0xFF3689E6
                            elseif kind == proto.CURSOR_WAIT then
                                movi @t1, 0xFF64BAFF
                            elseif kind == proto.CURSOR_POINTER then
                                movi @t1, 0xFFF2F6FF
                            end
                            if x == 0 then
                                movi @t1, 0xFF101010
                            elseif x == a1 then
                                movi @t1, 0xFF101010
                            elseif y == a0 then
                                movi @t1, 0xFF101010
                            end
                            mem32[a2 + x * 4] = t1:32
                            x += 1
                        end
                    end
                    y += 1
                end

                // If CURSOR_COPY, add green '+' badge in bottom-right quadrant
                if kind == proto.CURSOR_COPY then
                    y := half
                    y += 2
                    while y <u cpx do
                        a2 := y
                        movi @t0, pstate.CURSOR_MAX_PX
                        a2 *= t0
                        a2 <<= 2
                        a2 += dst
                        x := half
                        x += 2
                        while x <u cpx do
                            movi @t1, 0xFF68B723
                            mem32[a2 + x * 4] = t1:32
                            x += 1
                        end
                        y += 1
                    end
                end
            .done:
            end
            ret
        end

    // ensure_cursor_rendered(kind: u32)
    // Caches up to 8 GVEC cursor sprites at live scale_q16 (invalidated on scale change),
    // tracks scaled hotspot (hx, hy), and falls back cleanly to geometric cursor if absent.
    align 4
    ensure_cursor_rendered:
        do
            let kind @ abi.s0, cpx @ abi.s1, slot_px @ abi.s2, scr_vmo @ abi.s3, scr_va @ abi.s4, rendered @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(sc_q: u64, slot_idx: u64, pack_ptr: u64, pack_len: u64, surf: u8[blit.BlitSurface.SIZE], entry: u8[vector.PackEntry.SIZE], spec: u8[vector.RenderSpec.SIZE]), align 16
                kind:32 := a0:32
                if kind >=u pstate.CURSOR_KIND_COUNT then
                    kind = proto.CURSOR_DEFAULT
                end

                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.scale_q16]
                mem64[stack + frame.sc_q] = a0
                a1:32 = mem32[t0 + pstate.CompositorState.rendered_cursor_scale]
                a2:32 = mem32[t0 + pstate.CompositorState.rendered_cursor_kind]

                // Fast path: already active at current scale
                if a0:32 == a1:32 then
                    if a2:32 == kind:32 then
                        goto .done
                    end
                end

                // If scale changed (or first run), invalidate all 8 cache slots & recompute cursor_w/h
                if a0:32 ~= a1:32 then
                    addr @t1, cursor_cache_kinds
                    a3 = 0
                    movi @a4, 0xFFFFFFFF
                    while a3 <u CURSOR_CACHE_SLOTS do
                        mem32[t1 + a3 * 4] = a4:32
                        a3 += 1
                    end
                    addr @t1, cursor_cache_next
                    a3 = 0
                    mem32[t1] = a3:32
                    mem32[t0 + pstate.CompositorState.rendered_cursor_scale] = a0:32

                    a1 := a0
                    a0 = pstate.CURSOR_LOGICAL_PT
                    invoke math.scale_q16_min1
                    cpx := r0
                    if cpx <u 16 then
                        cpx = 16
                    end
                    if cpx >u pstate.CURSOR_MAX_PX then
                        cpx = pstate.CURSOR_MAX_PX
                    end
                    addr @t0, pstate.comp
                    mem32[t0 + pstate.CompositorState.cursor_w] = cpx:32
                    mem32[t0 + pstate.CompositorState.cursor_h] = cpx:32
                else
                    cpx:32 = mem32[t0 + pstate.CompositorState.cursor_w]
                end

                // Check 8-entry cursor sprite cache
                a0 = 0
                addr @t1, cursor_cache_kinds
                while a0 <u CURSOR_CACHE_SLOTS do
                    a1:32 = mem32[t1 + a0 * 4]
                    if a1:32 == kind:32 then
                        // Cache HIT!
                        slot_px := a0
                        movi @a2, pstate.CURSOR_MAX_PX * pstate.CURSOR_MAX_PX * 4
                        slot_px *= a2
                        addr @a2, cursor_cache_pixels
                        slot_px += a2
                        goto .commit_active
                    end
                    a0 += 1
                end

                // Cache MISS: allocate next round-robin slot
                addr @t1, cursor_cache_next
                a0:32 = mem32[t1]
                mem64[stack + frame.slot_idx] = a0
                a1 := a0
                a1 += 1
                a1 &= (CURSOR_CACHE_SLOTS - 1)
                mem32[t1] = a1:32

                slot_px := a0
                movi @a2, pstate.CURSOR_MAX_PX * pstate.CURSOR_MAX_PX * 4
                slot_px *= a2
                addr @a2, cursor_cache_pixels
                slot_px += a2

                // Zero slot pixel buffer
                a1 = 0
                movi @a2, pstate.CURSOR_MAX_PX * pstate.CURSOR_MAX_PX * 4
                t0 = 0
                while a1 <u a2 do
                    mem64[slot_px + a1] = t0
                    a1 += 8
                end

                scr_vmo = 0
                scr_va = 0
                rendered = 0

                // Prefer icons.gvp (has all 24 cursors), fallback to core_icons.gvp
                addr @a0, name_full_icons_gvp
                invoke grd1_find
                if r0 == 0 then
                    addr @a0, name_icons_gvp
                    invoke grd1_find
                end
                if r0 == 0 then
                    goto .fallback
                end
                mem64[stack + frame.pack_ptr] = r0
                mem64[stack + frame.pack_len] = r1

                a0 := kind
                invoke cursor_meta_lookup
                a3 := r1                    // name_len (must read r1 before writing a2/rdx on sysv_x64!)
                a2 := r0                    // name_ptr
                a0 = mem64[stack + frame.pack_ptr]
                a1 = mem64[stack + frame.pack_len]
                addr_stack @a4, frame.entry
                invoke vector.pack_find
                if r0 ~= vector.ERR_OK then
                    goto .fallback
                end

                // Allocate temporary 512 KiB scratch VMO for GVEC rasterizer
                a0 = sc.SYS_VMOBJ_CREATE
                movi @a1, pstate.HANDLE_SELF_JOB
                movi @a2, CURSOR_SCRATCH_BYTES
                a3 = 0
                a4 = 0
                a5 = 0
                invoke usys.u_syscall5
                if r1 ~= err.OK then
                    goto .fallback
                end
                scr_vmo := r0

                movi @a0, pstate.HANDLE_SELF_SPACE
                a1 = 0
                a2 := scr_vmo
                a3 = 0
                movi @a4, CURSOR_SCRATCH_BYTES
                a5 = mm.VM_PROT_READ | mm.VM_PROT_WRITE
                invoke usys.u_sys_vm_map
                if r1 ~= err.OK then
                    goto .fallback
                end
                scr_va := r0

                addr_stack @a0, frame.surf
                a1 := slot_px
                a2 := cpx
                a3 := cpx
                a4 = pstate.CURSOR_MAX_PX
                invoke blit.blit_surface_init

                addr_stack @t0, frame.spec
                addr_stack @a1, frame.entry
                t1 = mem64[a1 + vector.PackEntry.payload_ptr]
                mem64[t0 + vector.RenderSpec.src_ptr] = t1
                t1:32 = mem32[a1 + vector.PackEntry.payload_len]
                mem64[t0 + vector.RenderSpec.src_len] = t1
                mem64[t0 + vector.RenderSpec.scratch_ptr] = scr_va
                movi @t1, CURSOR_SCRATCH_BYTES
                mem64[t0 + vector.RenderSpec.scratch_len] = t1
                t1 = 0
                mem32[t0 + vector.RenderSpec.dst_x] = t1:32
                mem32[t0 + vector.RenderSpec.dst_y] = t1:32
                mem32[t0 + vector.RenderSpec.dst_width] = cpx:32
                mem32[t0 + vector.RenderSpec.dst_height] = cpx:32
                mem32[t0 + vector.RenderSpec.tint_argb] = t1:32
                t1 = mem8[a1 + vector.PackEntry.kind]
                if t1 == vector.PACK_KIND_DEFLATE then
                    t1 = vector.RENDER_DEFLATE
                else
                    t1 = 0
                end
                mem32[t0 + vector.RenderSpec.flags] = t1:32
                t1 = 0
                mem64[t0 + vector.RenderSpec.out_diag] = t1

                addr_stack @a0, frame.surf
                addr_stack @a1, frame.spec
                invoke vector.render
                if r0 == vector.ERR_OK then
                    a0 := slot_px
                    movi @a1, pstate.CURSOR_MAX_PX * pstate.CURSOR_MAX_PX
                    invoke blit.premul_buffer
                    rendered = 1
                end

            .fallback:
                a0 := scr_vmo
                a1 := scr_va
                movi @a2, CURSOR_SCRATCH_BYTES
                invoke pstate.unmap_and_close_vmo

                if rendered == 0 then
                    a0 := cpx
                    a1 := kind
                    a2 := slot_px
                    invoke draw_fallback_cursor
                end

                // Record newly populated cache slot
                a0 = mem64[stack + frame.slot_idx]
                addr @t1, cursor_cache_kinds
                mem32[t1 + a0 * 4] = kind:32

            .commit_active:
                // Scale exact hotspot (hx, hy) to physical px
                a0 := kind
                invoke cursor_hotspot_pt
                a0 := r0
                scr_vmo := r1               // save hy_pt across scale_q16
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16
                addr @t0, pstate.comp
                mem32[t0 + pstate.CompositorState.cursor_hot_x] = r0:32
                a0 := scr_vmo
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16
                addr @t0, pstate.comp
                mem32[t0 + pstate.CompositorState.cursor_hot_y] = r0:32

                mem64[t0 + pstate.CompositorState.active_cursor_ptr] = slot_px
                mem32[t0 + pstate.CompositorState.rendered_cursor_kind] = kind:32

                // Log cursor switch beacon
                addr @a0, str_cur_log_pfx
                invoke pstate.log_cstr
                a0 := kind
                invoke pstate.log_u64_dec
                addr @a0, str_cur_nl
                invoke pstate.log_cstr
            .done:
            end
            ret
        end

    // render_cursor_bitmap() — resolves effective cursor & renders/caches it at live scale_q16
    align 4
    render_cursor_bitmap:
        do
            let a0 @ abi.arg0, r0 @ abi.ret0
            frame save abi.lr, align 16
                invoke pstate.resolve_effective_cursor
                a0 := r0
                invoke ensure_cursor_rendered
            end
            ret
        end

    // restore_wallpaper_rect(x, y, w, h) — fast row copy from wallpaper_va -> scanout_va
    align 4
    restore_wallpaper_rect:
        do
            let rx @ abi.s0, ry @ abi.s1, rw @ abi.s2, rh @ abi.s3, stride @ abi.s4
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let t0 @ abi.t0, t1 @ abi.t1
            if a2 == 0 then
                ret
            end
            if a3 == 0 then
                ret
            end
            frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
                rx:32 := a0:32
                ry:32 := a1:32
                rw:32 := a2:32
                rh:32 := a3:32
                addr @t0, pstate.comp
                stride:32 = mem32[t0 + pstate.CompositorState.screen_stride_bytes]
                a0 = mem64[t0 + pstate.CompositorState.wallpaper_va]
                a1 = mem64[t0 + pstate.CompositorState.scanout_va]

                // Starting byte offset = ry * stride + rx * 4
                a2 := ry
                a2 *= stride
                a3 := rx
                a3 <<= 2
                a2 += a3
                a0 += a2
                a1 += a2

                a4 := rw
                a4 <<= 2                    // row_bytes
                a5 = 0                      // row counter
                while a5 <u rh do
                    a2 = 0
                    while a2 <u a4 do
                        t1 := a2
                        t1 += 8
                        if t1 <=u a4 then
                            t0 = mem64[a0 + a2]
                            mem64[a1 + a2] = t0
                            a2 += 8
                        else
                            t0:32 = mem32[a0 + a2]
                            mem32[a1 + a2] = t0:32
                            a2 += 4
                        end
                    end
                    a0 += stride
                    a1 += stride
                    a5 += 1
                end
            end
            ret
        end

    // composite_surface_slot(dst_surf_ptr, slot_ptr)
    // Draws shadow (unless FLAG_NO_SHADOW), backdrop blur (if FLAG_BACKDROP_BLUR), and surface via blit_retina.
    align 4
    composite_surface_slot:
        do
            let dst_s @ abi.s0, slotp @ abi.s1, px_x @ abi.s2, px_y @ abi.s3, px_w @ abi.s4, px_h @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1

            t0 = mem64[a1 + pstate.SurfaceSlot.act_va]
            if t0 == 0 then
                ret
            end
            t0:32 = mem32[a1 + pstate.SurfaceSlot.has_presented]
            if t0:32 == 0 then
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(sc_q: u64, rad_px: u64, sflags: u64, sh_spec: u8[effects.ShadowSpec.SIZE], bl_spec: u8[surface.RetinaBlitSpec.SIZE]), align 16
                dst_s := a0
                slotp := a1

                addr @t0, pstate.comp
                a1:32 = mem32[t0 + pstate.CompositorState.scale_q16]
                mem64[stack + frame.sc_q] = a1

                // Compute physical destination rect
                a0:32 = mem32[slotp + pstate.SurfaceSlot.x]
                if_arch x86
                    movsxd @a0, @a0:32
                elseif_arch aarch64
                    sxtw @a0, @a0:32
                end
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16
                px_x := r0

                a0:32 = mem32[slotp + pstate.SurfaceSlot.y]
                if_arch x86
                    movsxd @a0, @a0:32
                elseif_arch aarch64
                    sxtw @a0, @a0:32
                end
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16
                px_y := r0

                a0:32 = mem32[slotp + pstate.SurfaceSlot.width]
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                px_w := r0

                a0:32 = mem32[slotp + pstate.SurfaceSlot.height]
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                px_h := r0

                // Apply active workspace horizontal slide offset to windows & dialogs
                t0:32 = mem32[slotp + pstate.SurfaceSlot.role]
                if t0:32 == proto.ROLE_WINDOW then
                    addr @t1, pstate.comp
                    a0:32 = mem32[t1 + pstate.CompositorState.ws_slide_px]
                    if a0:32 ~= 0 then
                        if_arch x86
                            movsxd @a0, @a0:32
                        elseif_arch aarch64
                            sxtw @a0, @a0:32
                        end
                        px_x += a0
                    end
                elseif t0:32 == proto.ROLE_DIALOG then
                    addr @t1, pstate.comp
                    a0:32 = mem32[t1 + pstate.CompositorState.ws_slide_px]
                    if a0:32 ~= 0 then
                        if_arch x86
                            movsxd @a0, @a0:32
                        elseif_arch aarch64
                            sxtw @a0, @a0:32
                        end
                        px_x += a0
                    end
                end

                // Apply subtle window-open ease-out scale (0.94 -> 1.00 over 120 ms; never on ROLE_PANEL)
                t0:32 = mem32[slotp + pstate.SurfaceSlot.role]
                if t0:32 ~= proto.ROLE_PANEL then
                    a0:32 = mem32[slotp + pstate.SurfaceSlot.open_anim_q16]
                    movi @t0, math.SCALE_ONE
                    if a0:32 <u t0:32 then
                        // s = 61604 + ((3932 * a0) >> 16)
                        movi @t1, 3932
                        a0 *= t1
                        a0 >>= 16
                        movi @t1, 61604
                        a0 += t1
                        a1 := px_w
                        a1 *= a0
                        a1 >>= 16
                        if a1 == 0 then
                            a1 = 1
                        end
                        a2 := px_h
                        a2 *= a0
                        a2 >>= 16
                        if a2 == 0 then
                            a2 = 1
                        end
                        t0 := px_w
                        t0 -= a1
                        t0 >>= 1
                        px_x += t0
                        t0 := px_h
                        t0 -= a2
                        t0 >>= 1
                        px_y += t0
                        px_w := a1
                        px_h := a2
                    end
                end

                // Quick reject against clip rect (expanded by 64px for shadow spread)
                a0:32 = mem32[dst_s + blit.BlitSurface.clip_x0]
                a1:32 = mem32[dst_s + blit.BlitSurface.clip_y0]
                a2:32 = mem32[dst_s + blit.BlitSurface.clip_x1]
                a3:32 = mem32[dst_s + blit.BlitSurface.clip_y1]
                t0 := px_x
                t0 += px_w
                t0 += 64
                if t0 <=s a0 then
                    goto .done
                end
                t0 := px_x
                t0 -= 64
                if t0 >=s a2 then
                    goto .done
                end
                t0 := px_y
                t0 += px_h
                t0 += 64
                if t0 <=s a1 then
                    goto .done
                end
                t0 := px_y
                t0 -= 64
                if t0 >=s a3 then
                    goto .done
                end

                // Compute scaled corner radius (0 when maximized or FLAG_ROUNDED_CLIP clear)
                t0:32 = mem32[slotp + pstate.SurfaceSlot.surface_flags]
                mem64[stack + frame.sflags] = t0
                t1 = 0
                a0 := t0
                a0 &= proto.FLAG_ROUNDED_CLIP
                if a0 ~= 0 then
                    a0:32 = mem32[slotp + pstate.SurfaceSlot.states]
                    a0 &= proto.STATE_MAXIMIZED
                    if a0 == 0 then
                        a0:32 = mem32[slotp + pstate.SurfaceSlot.corner_radius]
                        if a0 ~= 0 then
                            a1 = mem64[stack + frame.sc_q]
                            invoke math.scale_q16_min1
                            t1 := r0
                        end
                    end
                end
                mem64[stack + frame.rad_px] = t1

                // 1. Elevation shadow unless FLAG_NO_SHADOW or STATE_MAXIMIZED
                t0 = mem64[stack + frame.sflags]
                t0 &= proto.FLAG_NO_SHADOW
                if t0 == 0 then
                    t0:32 = mem32[slotp + pstate.SurfaceSlot.states]
                    t1 := t0
                    t1 &= proto.STATE_MAXIMIZED
                    if t1 == 0 then
                        addr_stack @a1, frame.sh_spec
                        mem32[a1 + effects.ShadowSpec.x] = px_x:32
                        mem32[a1 + effects.ShadowSpec.y] = px_y:32
                        mem32[a1 + effects.ShadowSpec.width] = px_w:32
                        mem32[a1 + effects.ShadowSpec.height] = px_h:32
                        t1 = mem64[stack + frame.rad_px]
                        mem32[a1 + effects.ShadowSpec.corner_radius] = t1:32

                        t0 &= proto.STATE_FOCUSED
                        if t0 ~= 0 then
                            a0 = 6
                            a2 = 18
                            a3 = 110
                        else
                            a0 = 4
                            a2 = 12
                            a3 = 64
                        end
                        mem32[a1 + effects.ShadowSpec.alpha] = a3:32
                        // offset_y = scale_q16_min1(a0, sc_q)
                        a1 = mem64[stack + frame.sc_q]
                        invoke math.scale_q16_min1
                        addr_stack @t0, frame.sh_spec
                        mem32[t0 + effects.ShadowSpec.offset_y] = r0:32

                        t1:32 = mem32[slotp + pstate.SurfaceSlot.states]
                        t1 &= proto.STATE_FOCUSED
                        if t1 ~= 0 then
                            a0 = 18
                        else
                            a0 = 12
                        end
                        a1 = mem64[stack + frame.sc_q]
                        invoke math.scale_q16_min1
                        addr_stack @a1, frame.sh_spec
                        mem32[a1 + effects.ShadowSpec.spread] = r0:32

                        a0 := dst_s
                        invoke effects.draw_elevation_shadow
                    end
                end

                // 2. Frosted backdrop blur if FLAG_BACKDROP_BLUR set
                t0 = mem64[stack + frame.sflags]
                t0 &= proto.FLAG_BACKDROP_BLUR
                if t0 ~= 0 then
                    // Default blur region = full surface rect
                    a0 := px_x
                    a1 := px_y
                    a2 := px_x
                    a2 += px_w
                    a3 := px_y
                    a3 += px_h

                    // For ANCHOR_BOTTOM panels (Pelipper dock), blur ONLY the floating dock capsule
                    // region (bottom 64..6 pt, inset 4 pt horizontally) so transparent tooltip/menu headroom has ZERO blur halo!
                    t0:32 = mem32[slotp + pstate.SurfaceSlot.role]
                    if t0:32 == proto.ROLE_PANEL then
                        t0:32 = mem32[slotp + pstate.SurfaceSlot.anchor]
                        if t0:32 == proto.ANCHOR_BOTTOM then
                            a0 = 64
                            a1 = mem64[stack + frame.sc_q]
                            invoke math.scale_q16_min1
                            t1 := px_y
                            t1 += px_h
                            if t1 >s r0 then
                                t1 -= r0
                            else
                                t1 := px_y
                            end
                            mem64[stack + frame.bl_spec + 0] = t1       // cap_y0

                            a0 = 6
                            a1 = mem64[stack + frame.sc_q]
                            invoke math.scale_q16_min1
                            t1 := px_y
                            t1 += px_h
                            if t1 >s r0 then
                                t1 -= r0
                            end
                            mem64[stack + frame.bl_spec + 8] = t1       // cap_y1

                            a0 = 4
                            a1 = mem64[stack + frame.sc_q]
                            invoke math.scale_q16_min1
                            t0 := r0
                            a0 := px_x
                            a0 += t0
                            a2 := px_x
                            a2 += px_w
                            a2 -= t0
                            a1 = mem64[stack + frame.bl_spec + 0]
                            a3 = mem64[stack + frame.bl_spec + 8]
                        end
                    end

                    // Clamp blur box against dst_s clip rect
                    t0:32 = mem32[dst_s + blit.BlitSurface.clip_x0]
                    if a0 <s t0 then
                        a0 := t0
                    end
                    t0:32 = mem32[dst_s + blit.BlitSurface.clip_y0]
                    if a1 <s t0 then
                        a1 := t0
                    end
                    t0:32 = mem32[dst_s + blit.BlitSurface.clip_x1]
                    if a2 >s t0 then
                        a2 := t0
                    end
                    t0:32 = mem32[dst_s + blit.BlitSurface.clip_y1]
                    if a3 >s t0 then
                        a3 := t0
                    end
                    if a2 >s a0 then
                        if a3 >s a1 then
                            a2 -= a0        // bw
                            a3 -= a1        // bh
                            // ptr = dst_s.pixels + (a1 * stride_px + a0) * 4
                            t0:32 = mem32[dst_s + blit.BlitSurface.stride_px]
                            t1 := a1
                            t1 *= t0
                            t1 += a0
                            t1 <<= 2
                            a0 = mem64[dst_s + blit.BlitSurface.pixels]
                            a0 += t1
                            a1 := a2        // width
                            a2 := a3        // height
                            a3 := t0        // stride_px
                            a4 = 10         // blur radius
                            addr @a5, blur_scratch
                            invoke effects.blur_box_separable
                        end
                    end
                end

                // 3. Blit active surface buffer via surface.blit_retina
                addr_stack @a1, frame.bl_spec
                t0 = mem64[slotp + pstate.SurfaceSlot.act_va]
                t1:32 = mem32[slotp + pstate.SurfaceSlot.act_slot_idx]
                if t1 ~= 0 then
                    a0 = mem64[slotp + pstate.SurfaceSlot.act_slot_stride]
                    t0 += a0
                end
                mem64[a1 + surface.RetinaBlitSpec.src_pixels] = t0
                t0:32 = mem32[slotp + pstate.SurfaceSlot.act_width]
                t1:32 = mem32[slotp + pstate.SurfaceSlot.act_height]
                // Never stretch a ROLE_PANEL buffer when panel resizes before MSG_PRESENT:
                // clamp both src and dst to min(act, px) for a 1:1 unstretched blit.
                a0:32 = mem32[slotp + pstate.SurfaceSlot.role]
                if a0:32 == proto.ROLE_PANEL then
                    if t0:32 <u px_w:32 then
                        px_w:32 := t0:32
                    elseif px_w:32 <u t0:32 then
                        t0:32 := px_w:32
                    end
                    if t1:32 <u px_h:32 then
                        px_h:32 := t1:32
                    elseif px_h:32 <u t1:32 then
                        t1:32 := px_h:32
                    end
                end
                mem32[a1 + surface.RetinaBlitSpec.src_width] = t0:32
                mem32[a1 + surface.RetinaBlitSpec.src_height] = t1:32
                a0:32 = mem32[slotp + pstate.SurfaceSlot.act_stride_bytes]
                a0 >>= 2
                mem32[a1 + surface.RetinaBlitSpec.src_stride_px] = a0:32
                mem32[a1 + surface.RetinaBlitSpec.dst_x] = px_x:32
                mem32[a1 + surface.RetinaBlitSpec.dst_y] = px_y:32
                mem32[a1 + surface.RetinaBlitSpec.dst_width] = px_w:32
                mem32[a1 + surface.RetinaBlitSpec.dst_height] = px_h:32
                a0 = mem64[stack + frame.rad_px]
                mem32[a1 + surface.RetinaBlitSpec.corner_radius] = a0:32

                // Build blit flags: BLIT_FLAG_PREMUL + optional BLIT_FLAG_BILINEAR when scaling
                a2 = 0
                a0 = mem64[stack + frame.sflags]
                a0 &= proto.FLAG_PREMUL_ALPHA
                if a0 ~= 0 then
                    a2 |= surface.BLIT_FLAG_PREMUL
                else
                    a0:32 = mem32[slotp + pstate.SurfaceSlot.act_pixel_fmt]
                    if a0:32 == proto.PIXEL_ARGB8888_PREMUL then
                        a2 |= surface.BLIT_FLAG_PREMUL
                    end
                end
                if t0:32 ~= px_w:32 then
                    a2 |= surface.BLIT_FLAG_BILINEAR
                elseif t1:32 ~= px_h:32 then
                    a2 |= surface.BLIT_FLAG_BILINEAR
                end
                mem32[a1 + surface.RetinaBlitSpec.flags] = a2:32
                a0 = 0
                mem32[a1 + surface.RetinaBlitSpec._pad] = a0:32

                a0 := dst_s
                invoke surface.blit_retina
            .done:
            end
            ret
        end

    // composite_overview(dst_surf_ptr) — Gala Multitasking View: frosted blurred backdrop,
    // scaled live window thumbnails with hover highlight & close pill, miniature workspace cards + `+` button
    align 4
    composite_overview:
        do
            let dst_s @ abi.s0, cnt @ abi.s1, cols @ abi.s2, rows @ abi.s3, idx @ abi.s4, slotp @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(sw: u64, sh: u64, act_ws: u64, sc_q: u64, acc_c: u64, cur_s: u64, gx: u64, gy: u64, cw: u64, ch: u64, tx: u64, ty: u64, tw: u64, th: u64, ws_cw: u64, ws_ch: u64, ws_gap: u64, ws_addw: u64, sh_spec: u8[effects.ShadowSpec.SIZE], bl_spec: u8[surface.RetinaBlitSpec.SIZE], box_spec: u8[surface.RoundedBoxSpec.SIZE]), align 16
                dst_s := a0
                addr @t0, pstate.comp
                a1:32 = mem32[t0 + pstate.CompositorState.screen_w]
                a2:32 = mem32[t0 + pstate.CompositorState.screen_h]
                a3:32 = mem32[t0 + pstate.CompositorState.active_workspace]
                a4:32 = mem32[t0 + pstate.CompositorState.scale_q16]
                mem64[stack + frame.sw] = a1
                mem64[stack + frame.sh] = a2
                mem64[stack + frame.act_ws] = a3
                mem64[stack + frame.sc_q] = a4

                a0:32 = mem32[t0 + pstate.CompositorState.accent]
                a1 = color.SHADE_500
                invoke color.accent_shade
                mem64[stack + frame.acc_c] = r0

                // 1a. Frosted separable blur over clipped wallpaper backdrop
                a0:32 = mem32[dst_s + blit.BlitSurface.clip_x0]
                a1:32 = mem32[dst_s + blit.BlitSurface.clip_y0]
                a2:32 = mem32[dst_s + blit.BlitSurface.clip_x1]
                a3:32 = mem32[dst_s + blit.BlitSurface.clip_y1]
                if a2 >s a0 then
                    if a3 >s a1 then
                        a2 -= a0
                        a3 -= a1
                        t0:32 = mem32[dst_s + blit.BlitSurface.stride_px]
                        t1 := a1
                        t1 *= t0
                        t1 += a0
                        t1 <<= 2
                        a0 = mem64[dst_s + blit.BlitSurface.pixels]
                        a0 += t1
                        a1 := a2
                        a2 := a3
                        a3 := t0
                        a4 = 10
                        addr @a5, blur_scratch
                        invoke effects.blur_box_separable
                    end
                end

                // 1b. Dark translucent scrim over blurred wallpaper (animated alpha during overview transition)
                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.overview_anim_q16]
                movi @t1, math.SCALE_ONE
                if a0:32 >u t1:32 then
                    a0 := t1
                end
                a1 = 0x8C
                a1 *= a0
                a1 >>= 16
                a1 <<= 24
                movi @a5, 0x000B1018
                a5 |= a1
                a0 := dst_s
                a1 = 0
                a2 = 0
                a3 = mem64[stack + frame.sw]
                a4 = mem64[stack + frame.sh]
                invoke blit.blend_straight_rect

                // 2. Collect open ROLE_WINDOW surfaces on active workspace into z_order_list
                cnt = 0
                idx = 0
                while idx <u pstate.MAX_SURFACES do
                    a0 := idx
                    invoke pstate.slot_ptr
                    slotp := r0
                    // Clear overview hit-rect first
                    t0 = 0
                    mem32[slotp + pstate.SurfaceSlot.overview_w] = t0:32
                    mem32[slotp + pstate.SurfaceSlot.overview_h] = t0:32
                    t0:32 = mem32[slotp + pstate.SurfaceSlot.in_use]
                    if t0:32 >=u 2 then
                        t0:32 = mem32[slotp + pstate.SurfaceSlot.role]
                        if t0:32 == proto.ROLE_WINDOW then
                            t0:32 = mem32[slotp + pstate.SurfaceSlot.workspace]
                            t1 = mem64[stack + frame.act_ws]
                            if t0:32 == t1:32 then
                                addr @t0, z_order_list
                                mem32[t0 + cnt * 4] = idx:32
                                cnt += 1
                            end
                        end
                    end
                    idx += 1
                end

                if cnt ~= 0 then
                    // Grid dimensions
                    if cnt <=u 1 then
                        cols = 1
                    elseif cnt <=u 4 then
                        cols = 2
                    elseif cnt <=u 9 then
                        cols = 3
                    else
                        cols = 4
                    end
                    a0 := cnt
                    a0 += cols
                    a0 -= 1
                    a1 := cols
                    invoke math.divide_unsigned_64
                    rows := r0

                    // Grid outer bounds: margin_x = sw/10, top = sh/10, bottom reserve = sh/6
                    a0 = mem64[stack + frame.sw]
                    a1 = 10
                    invoke math.divide_unsigned_64
                    t0 := r0
                    mem64[stack + frame.gx] = t0
                    a0 = mem64[stack + frame.sw]
                    t0 <<= 1
                    a0 -= t0
                    a1 := cols
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.cw] = r0

                    a0 = mem64[stack + frame.sh]
                    a1 = 10
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.gy] = r0
                    a0 = mem64[stack + frame.sh]
                    t0 = 7
                    a0 *= t0
                    a1 = 10
                    invoke math.divide_unsigned_64
                    a0 := r0
                    a1 := rows
                    invoke math.divide_unsigned_64
                    mem64[stack + frame.ch] = r0

                    idx = 0
                    while idx <u cnt do
                        addr @t0, z_order_list
                        a0:32 = mem32[t0 + idx * 4]
                        mem64[stack + frame.cur_s] = a0
                        invoke pstate.slot_ptr
                        slotp := r0

                        // col = idx % cols, row = idx / cols
                        a0 := idx
                        a1 := cols
                        invoke math.divide_unsigned_64
                        // a2 = row, col = idx - row * cols
                        a2 := r0
                        t0 := a2
                        t0 *= cols
                        t1 := idx
                        t1 -= t0            // col

                        // Cell origin
                        a0 = mem64[stack + frame.cw]
                        a0 *= t1
                        a1 = mem64[stack + frame.gx]
                        a0 += a1
                        a0 += 20
                        mem64[stack + frame.tx] = a0

                        a0 = mem64[stack + frame.ch]
                        a0 *= a2
                        a1 = mem64[stack + frame.gy]
                        a0 += a1
                        a0 += 20
                        mem64[stack + frame.ty] = a0

                        // Max thumbnail box inside cell (60% of cell, aspect-preserving)
                        a0 = mem64[stack + frame.cw]
                        if a0 >u 40 then
                            a0 -= 40
                        end
                        a1 = mem64[stack + frame.ch]
                        if a1 >u 40 then
                            a1 -= 40
                        end
                        // Cap to <= 65% of screen so even a single window shrinks noticeably in overview
                        t0 = mem64[stack + frame.sw]
                        t1 = 6
                        t0 *= t1
                        t0 >>= 3            // 75%
                        if a0 >u t0 then
                            a0 := t0
                        end
                        t0 = mem64[stack + frame.sh]
                        t1 = 5
                        t0 *= t1
                        t0 >>= 3            // 62.5%
                        if a1 >u t0 then
                            a1 := t0
                        end

                        // Preserve window aspect ratio using act_width / act_height (fallback logical width/height)
                        t0:32 = mem32[slotp + pstate.SurfaceSlot.act_width]
                        t1:32 = mem32[slotp + pstate.SurfaceSlot.act_height]
                        if t0 == 0 then
                            t0:32 = mem32[slotp + pstate.SurfaceSlot.width]
                            t1:32 = mem32[slotp + pstate.SurfaceSlot.height]
                        end
                        if t0 == 0 then
                            t0 = 320
                        end
                        if t1 == 0 then
                            t1 = 240
                        end

                        // Scale to fit (a0, a1): compare a0 * t1 vs a1 * t0
                        a2 := a0
                        a2 *= t1
                        a3 := a1
                        a3 *= t0
                        if a2 <=u a3 then
                            // Width-bound: tw = a0, th = (a0 * t1) / t0
                            mem64[stack + frame.tw] = a0
                            a0 := a2
                            a1 := t0
                            invoke math.divide_unsigned_64
                            if r0 == 0 then
                                r0 = 1
                            end
                            mem64[stack + frame.th] = r0
                        else
                            // Height-bound: th = a1, tw = (a1 * t0) / t1
                            mem64[stack + frame.th] = a1
                            a0 := a3
                            a1 := t1
                            invoke math.divide_unsigned_64
                            if r0 == 0 then
                                r0 = 1
                            end
                            mem64[stack + frame.tw] = r0
                        end

                        // Center thumbnail inside cell
                        a0 = mem64[stack + frame.cw]
                        if a0 >u 40 then
                            a0 -= 40
                        end
                        a1 = mem64[stack + frame.tw]
                        if a0 >u a1 then
                            a0 -= a1
                            a0 >>= 1
                            t0 = mem64[stack + frame.tx]
                            t0 += a0
                            mem64[stack + frame.tx] = t0
                        end
                        a0 = mem64[stack + frame.ch]
                        if a0 >u 40 then
                            a0 -= 40
                        end
                        a1 = mem64[stack + frame.th]
                        if a0 >u a1 then
                            a0 -= a1
                            a0 >>= 1
                            t0 = mem64[stack + frame.ty]
                            t0 += a0
                            mem64[stack + frame.ty] = t0
                        end

                        // Smooth Multitasking View zoom-in (1.08x -> 1.0x over 160 ms)
                        addr @t0, pstate.comp
                        a0:32 = mem32[t0 + pstate.CompositorState.overview_anim_q16]
                        movi @t1, math.SCALE_ONE
                        if a0:32 <u t1:32 then
                            // scale = 70779 - ((5243 * anim_q16) >> 16)
                            movi @t0, 5243
                            a0 *= t0
                            a0 >>= 16
                            movi @t0, 70779
                            t0 -= a0
                            a1 = mem64[stack + frame.tw]
                            a2 := a1
                            a2 *= t0
                            a2 >>= 16
                            if a2 == 0 then
                                a2 = 1
                            end
                            a3 = mem64[stack + frame.th]
                            a4 := a3
                            a4 *= t0
                            a4 >>= 16
                            if a4 == 0 then
                                a4 = 1
                            end
                            if a2 >u a1 then
                                t0 := a2
                                t0 -= a1
                                t0 >>= 1
                                t1 = mem64[stack + frame.tx]
                                if t1 >=u t0 then
                                    t1 -= t0
                                else
                                    t1 = 0
                                end
                                mem64[stack + frame.tx] = t1
                            end
                            if a4 >u a3 then
                                t0 := a4
                                t0 -= a3
                                t0 >>= 1
                                t1 = mem64[stack + frame.ty]
                                if t1 >=u t0 then
                                    t1 -= t0
                                else
                                    t1 = 0
                                end
                                mem64[stack + frame.ty] = t1
                            end
                            mem64[stack + frame.tw] = a2
                            mem64[stack + frame.th] = a4
                        end

                        // Store overview hit-test bounds on SurfaceSlot
                        t0 = mem64[stack + frame.tx]
                        mem32[slotp + pstate.SurfaceSlot.overview_x] = t0:32
                        t0 = mem64[stack + frame.ty]
                        mem32[slotp + pstate.SurfaceSlot.overview_y] = t0:32
                        t0 = mem64[stack + frame.tw]
                        mem32[slotp + pstate.SurfaceSlot.overview_w] = t0:32
                        t0 = mem64[stack + frame.th]
                        mem32[slotp + pstate.SurfaceSlot.overview_h] = t0:32

                        // Elevation shadow behind thumbnail
                        addr_stack @a1, frame.sh_spec
                        t0 = mem64[stack + frame.tx]
                        mem32[a1 + effects.ShadowSpec.x] = t0:32
                        t0 = mem64[stack + frame.ty]
                        mem32[a1 + effects.ShadowSpec.y] = t0:32
                        t0 = mem64[stack + frame.tw]
                        mem32[a1 + effects.ShadowSpec.width] = t0:32
                        t0 = mem64[stack + frame.th]
                        mem32[a1 + effects.ShadowSpec.height] = t0:32
                        t0 = 8
                        mem32[a1 + effects.ShadowSpec.corner_radius] = t0:32
                        t0 = 6
                        mem32[a1 + effects.ShadowSpec.offset_y] = t0:32
                        t0 = 16
                        mem32[a1 + effects.ShadowSpec.spread] = t0:32
                        t0 = 128
                        mem32[a1 + effects.ShadowSpec.alpha] = t0:32
                        a0 := dst_s
                        invoke effects.draw_elevation_shadow

                        // Check if this card is hovered or focused -> draw crisp Aqua highlight frame
                        a4 = 0
                        addr @t0, pstate.comp
                        a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                        a1:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                        a2 = mem64[stack + frame.tx]
                        a3 = mem64[stack + frame.ty]
                        if a0 >=s a2 then
                            t1 = mem64[stack + frame.tw]
                            a2 += t1
                            if a0 <s a2 then
                                if a1 >=s a3 then
                                    t1 = mem64[stack + frame.th]
                                    a3 += t1
                                    if a1 <s a3 then
                                        a4 = 1
                                    end
                                end
                            end
                        end
                        if a4 == 0 then
                            a0:32 = mem32[t0 + pstate.CompositorState.focused_slot]
                            a1 = mem64[stack + frame.cur_s]
                            if a0:32 == a1:32 then
                                a4 = 1
                            end
                        end
                        if a4 ~= 0 then
                            addr_stack @a1, frame.box_spec
                            t0 = mem64[stack + frame.tx]
                            if t0 >=u 2 then
                                t0 -= 2
                            end
                            mem32[a1 + surface.RoundedBoxSpec.x] = t0:32
                            t0 = mem64[stack + frame.ty]
                            if t0 >=u 2 then
                                t0 -= 2
                            end
                            mem32[a1 + surface.RoundedBoxSpec.y] = t0:32
                            t0 = mem64[stack + frame.tw]
                            t0 += 4
                            mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                            t0 = mem64[stack + frame.th]
                            t0 += 4
                            mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                            t0 = 10
                            mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                            t0 = 0
                            mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                            t0 = mem64[stack + frame.acc_c]
                            mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                            mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                            movi @t0, 0xCCFFFFFF
                            mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                            t0 = 0
                            mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                            a0 := dst_s
                            invoke surface.draw_bordered_box
                        end

                        // Blit live thumbnail buffer via surface.blit_retina (bilinear scaled)
                        t0 = mem64[slotp + pstate.SurfaceSlot.act_va]
                        if t0 ~= 0 then
                            t1:32 = mem32[slotp + pstate.SurfaceSlot.act_slot_idx]
                            if t1 ~= 0 then
                                a0 = mem64[slotp + pstate.SurfaceSlot.act_slot_stride]
                                t0 += a0
                            end
                            addr_stack @a1, frame.bl_spec
                            mem64[a1 + surface.RetinaBlitSpec.src_pixels] = t0
                            t0:32 = mem32[slotp + pstate.SurfaceSlot.act_width]
                            mem32[a1 + surface.RetinaBlitSpec.src_width] = t0:32
                            t0:32 = mem32[slotp + pstate.SurfaceSlot.act_height]
                            mem32[a1 + surface.RetinaBlitSpec.src_height] = t0:32
                            t0:32 = mem32[slotp + pstate.SurfaceSlot.act_stride_bytes]
                            t0 >>= 2
                            mem32[a1 + surface.RetinaBlitSpec.src_stride_px] = t0:32
                            t0 = mem64[stack + frame.tx]
                            mem32[a1 + surface.RetinaBlitSpec.dst_x] = t0:32
                            t0 = mem64[stack + frame.ty]
                            mem32[a1 + surface.RetinaBlitSpec.dst_y] = t0:32
                            t0 = mem64[stack + frame.tw]
                            mem32[a1 + surface.RetinaBlitSpec.dst_width] = t0:32
                            t0 = mem64[stack + frame.th]
                            mem32[a1 + surface.RetinaBlitSpec.dst_height] = t0:32
                            t0 = 8
                            mem32[a1 + surface.RetinaBlitSpec.corner_radius] = t0:32
                            t0 = surface.BLIT_FLAG_PREMUL | surface.BLIT_FLAG_BILINEAR
                            mem32[a1 + surface.RetinaBlitSpec.flags] = t0:32
                            t0 = 0
                            mem32[a1 + surface.RetinaBlitSpec._pad] = t0:32
                            a0 := dst_s
                            invoke surface.blit_retina
                        end

                        // On hovered/focused card: draw dark bottom pill bar + crisp top-right red close `x` pill!
                        a4 = 0
                        addr @t0, pstate.comp
                        a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                        a1:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                        a2 = mem64[stack + frame.tx]
                        a3 = mem64[stack + frame.ty]
                        if a0 >=s a2 then
                            t1 = mem64[stack + frame.tw]
                            a2 += t1
                            if a0 <s a2 then
                                if a1 >=s a3 then
                                    t1 = mem64[stack + frame.th]
                                    a3 += t1
                                    if a1 <s a3 then
                                        a4 = 1
                                    end
                                end
                            end
                        end
                        if a4 == 0 then
                            a0:32 = mem32[t0 + pstate.CompositorState.focused_slot]
                            a1 = mem64[stack + frame.cur_s]
                            if a0:32 == a1:32 then
                                a4 = 1
                            end
                        end
                        if a4 ~= 0 then
                            // Dark translucent pill badge centered near bottom of card
                            a2 = mem64[stack + frame.tw]
                            if a2 >u 48 then
                                a2 -= 32
                                if a2 >u 148 then
                                    a2 = 148
                                end
                                t0 = mem64[stack + frame.tw]
                                t0 -= a2
                                t0 >>= 1
                                t1 = mem64[stack + frame.tx]
                                t0 += t1
                                a3 = mem64[stack + frame.ty]
                                t1 = mem64[stack + frame.th]
                                a3 += t1
                                if a3 >u 28 then
                                    a3 -= 28
                                end
                                addr_stack @a1, frame.box_spec
                                mem32[a1 + surface.RoundedBoxSpec.x] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec.y] = a3:32
                                mem32[a1 + surface.RoundedBoxSpec.width] = a2:32
                                t0 = 20
                                mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                                t0 = 10
                                mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                                t0 = 0
                                mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                                movi @t0, 0xD812161E
                                mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                                movi @t0, 0x66FFFFFF
                                mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                                t0 = 0
                                mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                                a0 := dst_s
                                invoke surface.draw_bordered_box
                            end

                            // Top-right red circular close pill (`22x22`) + crisp white `x` mark
                            a2 = mem64[stack + frame.tx]
                            t1 = mem64[stack + frame.tw]
                            a2 += t1
                            if a2 >u 12 then
                                a2 -= 12
                            end
                            a3 = mem64[stack + frame.ty]
                            if a3 >u 10 then
                                a3 -= 10
                            end
                            addr_stack @a1, frame.box_spec
                            mem32[a1 + surface.RoundedBoxSpec.x] = a2:32
                            mem32[a1 + surface.RoundedBoxSpec.y] = a3:32
                            t0 = 22
                            mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                            mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                            t0 = 11
                            mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                            t0 = 0
                            mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                            movi @t0, 0xFFED5353
                            mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                            movi @t0, 0xFFC6262E
                            mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                            movi @t0, 0xAAFFFFFF
                            mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                            t0 = 0
                            mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                            a0 := dst_s
                            invoke surface.draw_bordered_box

                            // Crisp white `x` cross inside the 22x22 close button
                            a2 = mem64[stack + frame.tx]
                            t1 = mem64[stack + frame.tw]
                            a2 += t1
                            if a2 >u 12 then
                                a2 -= 12
                            end
                            a3 = mem64[stack + frame.ty]
                            if a3 >u 10 then
                                a3 -= 10
                            end
                            a2 += 7
                            a3 += 7
                            mem64[stack + frame.ws_cw] = a2         // close_x0
                            mem64[stack + frame.ws_ch] = a3         // close_y0
                            a4 = 0
                            while a4 <u 7 do
                                mem64[stack + frame.cur_s] = a4
                                addr_stack @a1, frame.box_spec
                                a0 = mem64[stack + frame.ws_cw]
                                a0 += a4
                                mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                                a0 = mem64[stack + frame.ws_ch]
                                a0 += a4
                                mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                                t0 = 2
                                mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                                t0 = 0
                                mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                                movi @t0, 0xFFFFFFFF
                                mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                                t0 = 0
                                mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                                mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                                a0 := dst_s
                                invoke surface.draw_rounded_box

                                addr_stack @a1, frame.box_spec
                                t1 = mem64[stack + frame.cur_s]
                                a0 = mem64[stack + frame.ws_cw]
                                a0 += 6
                                a0 -= t1
                                mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                                a0 = mem64[stack + frame.ws_ch]
                                a0 += t1
                                mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                                a0 := dst_s
                                invoke surface.draw_rounded_box

                                a4 = mem64[stack + frame.cur_s]
                                a4 += 1
                            end
                        end

                        idx += 1
                    end
                end

                // 3. Render Gala miniature workspace thumbnail cards (108x68 pt) + `+` Add Workspace card!
                addr @t0, pstate.comp
                cols:32 = mem32[t0 + pstate.CompositorState.workspace_count]
                if cols == 0 then
                    cols = 1
                end
                if cols >u 4 then
                    cols = 4
                end

                a0 = 108
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                mem64[stack + frame.ws_cw] = r0
                a0 = 68
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                mem64[stack + frame.ws_ch] = r0
                a0 = 14
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                mem64[stack + frame.ws_gap] = r0
                a0 = 64
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                mem64[stack + frame.ws_addw] = r0

                // Center the workspace cards around sw / 2
                a0 = mem64[stack + frame.ws_cw]
                a1 = mem64[stack + frame.ws_gap]
                a0 += a1
                a0 *= cols
                a0 -= a1                        // total_ws_w = cols * (ws_cw + ws_gap) - ws_gap
                a1 = mem64[stack + frame.sw]
                if a1 >u a0 then
                    a1 -= a0
                    a1 >>= 1
                else
                    a1 = 0
                end
                mem64[stack + frame.gx] = a1    // first workspace card X

                a0 = 108
                a1 = mem64[stack + frame.sc_q]
                invoke math.scale_q16_min1
                t0 := r0
                a0 = mem64[stack + frame.sh]
                if a0 >u t0 then
                    a0 -= t0
                else
                    a0 = 0
                end
                mem64[stack + frame.gy] = a0    // workspace card Y (660..728 at 768p 1.0x)

                idx = 0
                while idx <u cols do
                    // card_x = gx + idx * (ws_cw + ws_gap)
                    t0 = mem64[stack + frame.ws_cw]
                    t1 = mem64[stack + frame.ws_gap]
                    t0 += t1
                    t0 *= idx
                    a0 = mem64[stack + frame.gx]
                    t0 += a0
                    mem64[stack + frame.tx] = t0

                    t1 = mem64[stack + frame.act_ws]
                    if idx == t1 then
                        // Active workspace: glowing Aqua border halo + bold bottom active bar (covers (486,726)!)
                        addr_stack @a1, frame.box_spec
                        a0 = mem64[stack + frame.tx]
                        if a0 >=u 2 then
                            a0 -= 2
                        end
                        mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                        a0 = mem64[stack + frame.gy]
                        if a0 >=u 2 then
                            a0 -= 2
                        end
                        mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                        a0 = mem64[stack + frame.ws_cw]
                        a0 += 4
                        mem32[a1 + surface.RoundedBoxSpec.width] = a0:32
                        a0 = mem64[stack + frame.ws_ch]
                        a0 += 4
                        mem32[a1 + surface.RoundedBoxSpec.height] = a0:32
                        t0 = 8
                        mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                        t0 = mem64[stack + frame.acc_c]
                        mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                        a0 := dst_s
                        invoke surface.draw_rounded_box

                        // Inner miniature wallpaper card (leaves crisp 2px Aqua halo + 4px bottom active bar!)
                        addr_stack @a1, frame.box_spec
                        a0 = mem64[stack + frame.tx]
                        mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                        a0 = mem64[stack + frame.gy]
                        mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                        a0 = mem64[stack + frame.ws_cw]
                        mem32[a1 + surface.RoundedBoxSpec.width] = a0:32
                        a0 = mem64[stack + frame.ws_ch]
                        if a0 >u 6 then
                            a0 -= 4
                        end
                        mem32[a1 + surface.RoundedBoxSpec.height] = a0:32
                        t0 = 6
                        mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                        movi @t0, 0xEE3B5B82
                        mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                        movi @t0, 0xEE1F314A
                        mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                        movi @t0, 0x66FFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                        movi @t0, 0x44FFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                        a0 := dst_s
                        invoke surface.draw_bordered_box
                    else
                        // Inactive workspace thumbnail card
                        addr_stack @a1, frame.box_spec
                        a0 = mem64[stack + frame.tx]
                        mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                        a0 = mem64[stack + frame.gy]
                        mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                        a0 = mem64[stack + frame.ws_cw]
                        mem32[a1 + surface.RoundedBoxSpec.width] = a0:32
                        a0 = mem64[stack + frame.ws_ch]
                        mem32[a1 + surface.RoundedBoxSpec.height] = a0:32
                        t0 = 6
                        mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                        movi @t0, 0xCC263244
                        mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                        movi @t0, 0xCC18202C
                        mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                        movi @t0, 0x55FFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                        movi @t0, 0x22FFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                        a0 := dst_s
                        invoke surface.draw_bordered_box
                    end

                    // Draw miniature top-bar hairline + workspace number pill dots inside card
                    addr_stack @a1, frame.box_spec
                    a0 = mem64[stack + frame.tx]
                    a0 += 4
                    mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                    a0 = mem64[stack + frame.gy]
                    a0 += 4
                    mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                    a0 = mem64[stack + frame.ws_cw]
                    if a0 >u 8 then
                        a0 -= 8
                    end
                    mem32[a1 + surface.RoundedBoxSpec.width] = a0:32
                    t0 = 3
                    mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                    t0 = 1
                    mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                    t0 = 0
                    mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                    movi @t0, 0x66000000
                    mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                    mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    t0 = 0
                    mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                    mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                    a0 := dst_s
                    invoke surface.draw_rounded_box

                    // Workspace index pips (1..4 crisp dots centered in miniature card)
                    a2 = 0
                    while a2 <=u idx do
                        addr_stack @a1, frame.box_spec
                        t0 := idx
                        t0 += 1
                        t1 = 10
                        t0 *= t1
                        t0 -= 4                     // total pips width
                        a0 = mem64[stack + frame.ws_cw]
                        if a0 >u t0 then
                            a0 -= t0
                            a0 >>= 1
                        else
                            a0 = 4
                        end
                        t1 = mem64[stack + frame.tx]
                        a0 += t1
                        t1 := a2
                        t0 = 10
                        t1 *= t0
                        a0 += t1
                        mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                        a0 = mem64[stack + frame.gy]
                        t1 = mem64[stack + frame.ws_ch]
                        t1 >>= 1
                        a0 += t1
                        a0 -= 3
                        mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                        t0 = 6
                        mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                        t0 = 3
                        mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                        movi @t0, 0xDDFFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                        mem64[stack + frame.cur_s] = a2
                        a0 := dst_s
                        invoke surface.draw_rounded_box
                        a2 = mem64[stack + frame.cur_s]
                        a2 += 1
                    end

                    idx += 1
                end

                // 4. `+` Add Workspace card when workspace_count < 4
                if cols <u 4 then
                    t0 = mem64[stack + frame.ws_cw]
                    t1 = mem64[stack + frame.ws_gap]
                    t0 += t1
                    t0 *= cols
                    a0 = mem64[stack + frame.gx]
                    t0 += a0
                    mem64[stack + frame.tx] = t0

                    addr_stack @a1, frame.box_spec
                    mem32[a1 + surface.RoundedBoxSpec.x] = t0:32
                    a0 = mem64[stack + frame.gy]
                    mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                    a0 = mem64[stack + frame.ws_addw]
                    mem32[a1 + surface.RoundedBoxSpec.width] = a0:32
                    a0 = mem64[stack + frame.ws_ch]
                    mem32[a1 + surface.RoundedBoxSpec.height] = a0:32
                    t0 = 6
                    mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                    t0 = 0
                    mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                    movi @t0, 0x881A2230
                    mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                    movi @t0, 0x88121822
                    mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    movi @t0, 0x66FFFFFF
                    mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                    movi @t0, 0x22FFFFFF
                    mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                    a0 := dst_s
                    invoke surface.draw_bordered_box

                    // Crisp white `+` horizontal & vertical bars centered in add card
                    addr_stack @a1, frame.box_spec
                    a0 = mem64[stack + frame.tx]
                    t1 = mem64[stack + frame.ws_addw]
                    t1 >>= 1
                    a0 += t1
                    a0 -= 8
                    mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                    a0 = mem64[stack + frame.gy]
                    t1 = mem64[stack + frame.ws_ch]
                    t1 >>= 1
                    a0 += t1
                    a0 -= 1
                    mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                    t0 = 16
                    mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                    t0 = 2
                    mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                    t0 = 1
                    mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                    t0 = 0
                    mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                    movi @t0, 0xEEFFFFFF
                    mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                    mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    t0 = 0
                    mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                    mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                    a0 := dst_s
                    invoke surface.draw_rounded_box

                    addr_stack @a1, frame.box_spec
                    a0 = mem64[stack + frame.tx]
                    t1 = mem64[stack + frame.ws_addw]
                    t1 >>= 1
                    a0 += t1
                    a0 -= 1
                    mem32[a1 + surface.RoundedBoxSpec.x] = a0:32
                    a0 = mem64[stack + frame.gy]
                    t1 = mem64[stack + frame.ws_ch]
                    t1 >>= 1
                    a0 += t1
                    a0 -= 8
                    mem32[a1 + surface.RoundedBoxSpec.y] = a0:32
                    t0 = 2
                    mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                    t0 = 16
                    mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                    a0 := dst_s
                    invoke surface.draw_rounded_box
                end
            end
            ret
        end

    // draw_snap_preview(dst_surf_ptr) — translucent Aqua-accented rounded edge-snap ghost behind dragged window
    align 4
    draw_snap_preview:
        do
            let dst_s @ abi.s0, mode @ abi.s1, sc_q @ abi.s2, sx @ abi.s3, sy @ abi.s4, sw @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1

            addr @t0, pstate.comp
            t1:32 = mem32[t0 + pstate.CompositorState.snap_preview_mode]
            if t1:32 == pstate.SNAP_NONE then
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(sh: u64, box: u8[surface.RoundedBoxSpec.SIZE]), align 16
                dst_s := a0
                mode := t1
                sc_q:32 = mem32[t0 + pstate.CompositorState.scale_q16]

                sx:32 = mem32[t0 + pstate.CompositorState.work_x]
                sy:32 = mem32[t0 + pstate.CompositorState.work_y]
                sw:32 = mem32[t0 + pstate.CompositorState.work_w]
                a2:32 = mem32[t0 + pstate.CompositorState.work_h]

                if mode == pstate.SNAP_LEFT then
                    sw >>= 1
                elseif mode == pstate.SNAP_RIGHT then
                    t1 := sw
                    t1 >>= 1
                    sx += t1
                    sw -= t1
                end

                // Inset by 4 pt on all sides so rounded Aqua border sits crisply inside screen edges
                if sw >u 16 then
                    sx += 4
                    sw -= 8
                end
                if a2 >u 16 then
                    sy += 4
                    a2 -= 8
                end
                mem64[stack + frame.sh] = a2

                // Scale logical rect to physical px
                a0 := sx
                a1 := sc_q
                invoke math.scale_q16
                sx := r0
                a0 := sy
                a1 := sc_q
                invoke math.scale_q16
                sy := r0
                a0 := sw
                a1 := sc_q
                invoke math.scale_q16_min1
                sw := r0
                a0 = mem64[stack + frame.sh]
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.sh] = r0

                a0 = 8
                a1 := sc_q
                invoke math.scale_q16_min1
                addr_stack @a1, frame.box
                mem32[a1 + surface.RoundedBoxSpec.x] = sx:32
                mem32[a1 + surface.RoundedBoxSpec.y] = sy:32
                mem32[a1 + surface.RoundedBoxSpec.width] = sw:32
                t0 = mem64[stack + frame.sh]
                mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                mem32[a1 + surface.RoundedBoxSpec.radius_px] = r0:32
                t0 = 0
                mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32

                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.accent]
                a1 = color.SHADE_500
                invoke color.accent_shade
                t0 := r0
                movi @t1, 0x00FFFFFF
                t0 &= t1
                // Translucent Aqua fill (~27%) + crisp solid-ish Aqua border + subtle top highlight
                a0 := t0
                movi @t1, 0x44000000
                a0 |= t1
                a2 := t0
                movi @t1, 0xDD000000
                a2 |= t1
                addr_stack @a1, frame.box
                mem32[a1 + surface.RoundedBoxSpec.fill_top] = a0:32
                mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = a0:32
                mem32[a1 + surface.RoundedBoxSpec.border_color] = a2:32
                movi @t1, 0x55FFFFFF
                mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t1:32

                a0 := dst_s
                invoke surface.draw_bordered_box
            end
            ret
        end

    // draw_alttab_overlay(dst_surf_ptr) — centered frosted-glass Alt+Tab switcher card + live tiles
    align 4
    draw_alttab_overlay:
        do
            let dst_s @ abi.s0, shown @ abi.s1, idx @ abi.s2, sc_q @ abi.s3, slotp @ abi.s4, acc_c @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1

            addr @t0, pstate.comp
            t1:32 = mem32[t0 + pstate.CompositorState.alttab_active]
            if t1:32 == 0 then
                ret
            end
            t1:32 = mem32[t0 + pstate.CompositorState.alttab_count]
            if t1:32 == 0 then
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(tw: u64, th: u64, gap: u64, pad: u64, cx: u64, cy: u64, cw: u64, ch: u64, tx: u64, ty: u64, sel_i: u64, rad: u64, sh_spec: u8[effects.ShadowSpec.SIZE], box: u8[surface.RoundedBoxSpec.SIZE], bl_spec: u8[surface.RetinaBlitSpec.SIZE]), align 16
                dst_s := a0
                addr @t0, pstate.comp
                shown:32 = mem32[t0 + pstate.CompositorState.alttab_count]
                if shown >u 6 then
                    shown = 6
                end
                t1:32 = mem32[t0 + pstate.CompositorState.alttab_index]
                mem64[stack + frame.sel_i] = t1
                sc_q:32 = mem32[t0 + pstate.CompositorState.scale_q16]

                a0:32 = mem32[t0 + pstate.CompositorState.accent]
                a1 = color.SHADE_500
                invoke color.accent_shade
                acc_c := r0

                // Scaled tile & card metrics (132x88 pt cards for crisp aspect-preserving previews)
                a0 = 132
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.tw] = r0
                a0 = 88
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.th] = r0
                a0 = 14
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.gap] = r0
                a0 = 18
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.pad] = r0
                a0 = 12
                a1 := sc_q
                invoke math.scale_q16_min1
                mem64[stack + frame.rad] = r0

                // card_w = shown * tw + (shown - 1) * gap + 2 * pad
                a0 = mem64[stack + frame.tw]
                a0 *= shown
                a1 := shown
                a1 -= 1
                a2 = mem64[stack + frame.gap]
                a1 *= a2
                a0 += a1
                a2 = mem64[stack + frame.pad]
                a2 <<= 1
                a0 += a2
                mem64[stack + frame.cw] = a0

                // card_h = th + 2 * pad
                a1 = mem64[stack + frame.th]
                a1 += a2
                mem64[stack + frame.ch] = a1

                addr @t0, pstate.comp
                a2:32 = mem32[t0 + pstate.CompositorState.screen_w]
                if a2 >u a0 then
                    a2 -= a0
                    a2 >>= 1
                else
                    a2 = 0
                end
                mem64[stack + frame.cx] = a2

                a3:32 = mem32[t0 + pstate.CompositorState.screen_h]
                if a3 >u a1 then
                    a3 -= a1
                    a3 >>= 1
                else
                    a3 = 0
                end
                mem64[stack + frame.cy] = a3

                // 1. Elevation shadow behind switcher card
                addr_stack @a1, frame.sh_spec
                t0 = mem64[stack + frame.cx]
                mem32[a1 + effects.ShadowSpec.x] = t0:32
                t0 = mem64[stack + frame.cy]
                mem32[a1 + effects.ShadowSpec.y] = t0:32
                t0 = mem64[stack + frame.cw]
                mem32[a1 + effects.ShadowSpec.width] = t0:32
                t0 = mem64[stack + frame.ch]
                mem32[a1 + effects.ShadowSpec.height] = t0:32
                t0 = mem64[stack + frame.rad]
                mem32[a1 + effects.ShadowSpec.corner_radius] = t0:32
                t0 = 6
                mem32[a1 + effects.ShadowSpec.offset_y] = t0:32
                t0 = 18
                mem32[a1 + effects.ShadowSpec.spread] = t0:32
                t0 = 128
                mem32[a1 + effects.ShadowSpec.alpha] = t0:32
                a0 := dst_s
                invoke effects.draw_elevation_shadow

                // 2. Frosted backdrop blur inside clipped card bounds
                a0 = mem64[stack + frame.cx]
                a1 = mem64[stack + frame.cy]
                a2 := a0
                t0 = mem64[stack + frame.cw]
                a2 += t0
                a3 := a1
                t0 = mem64[stack + frame.ch]
                a3 += t0
                t0:32 = mem32[dst_s + blit.BlitSurface.clip_x0]
                if a0 <s t0 then
                    a0 := t0
                end
                t0:32 = mem32[dst_s + blit.BlitSurface.clip_y0]
                if a1 <s t0 then
                    a1 := t0
                end
                t0:32 = mem32[dst_s + blit.BlitSurface.clip_x1]
                if a2 >s t0 then
                    a2 := t0
                end
                t0:32 = mem32[dst_s + blit.BlitSurface.clip_y1]
                if a3 >s t0 then
                    a3 := t0
                end
                if a2 >s a0 then
                    if a3 >s a1 then
                        a2 -= a0
                        a3 -= a1
                        t0:32 = mem32[dst_s + blit.BlitSurface.stride_px]
                        t1 := a1
                        t1 *= t0
                        t1 += a0
                        t1 <<= 2
                        a0 = mem64[dst_s + blit.BlitSurface.pixels]
                        a0 += t1
                        a1 := a2
                        a2 := a3
                        a3 := t0
                        a4 = 10
                        addr @a5, blur_scratch
                        invoke effects.blur_box_separable
                    end
                end

                // 3. Frosted-glass rounded container card
                addr_stack @a1, frame.box
                t0 = mem64[stack + frame.cx]
                mem32[a1 + surface.RoundedBoxSpec.x] = t0:32
                t0 = mem64[stack + frame.cy]
                mem32[a1 + surface.RoundedBoxSpec.y] = t0:32
                t0 = mem64[stack + frame.cw]
                mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                t0 = mem64[stack + frame.ch]
                mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                t0 = mem64[stack + frame.rad]
                mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                t0 = 0
                mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.theme]
                if t1:32 == color.THEME_DARK then
                    movi @t0, 0xCC1E242E
                    mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                    movi @t0, 0xCC161B22
                    mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    movi @t0, 0x88000000
                    mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                    movi @t0, 0x44FFFFFF
                    mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                else
                    movi @t0, 0xCCF5F7FA
                    mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                    movi @t0, 0xCCE8ECF2
                    mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    movi @t0, 0x66000000
                    mem32[a1 + surface.RoundedBoxSpec.border_color] = t0:32
                    movi @t0, 0xAAFFFFFF
                    mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                end
                a0 := dst_s
                invoke surface.draw_bordered_box

                // 4. Draw window tiles + Aqua highlight pill around selected tile
                idx = 0
                while idx <u shown do
                    a0 = mem64[stack + frame.tw]
                    a1 = mem64[stack + frame.gap]
                    a0 += a1
                    a0 *= idx
                    a1 = mem64[stack + frame.cx]
                    a2 = mem64[stack + frame.pad]
                    a0 += a1
                    a0 += a2
                    mem64[stack + frame.tx] = a0

                    a0 = mem64[stack + frame.cy]
                    a0 += a2
                    mem64[stack + frame.ty] = a0

                    t0 = mem64[stack + frame.sel_i]
                    if idx == t0 then
                        addr_stack @a1, frame.box
                        t0 = mem64[stack + frame.tx]
                        mem32[a1 + surface.RoundedBoxSpec.x] = t0:32
                        t0 = mem64[stack + frame.ty]
                        mem32[a1 + surface.RoundedBoxSpec.y] = t0:32
                        t0 = mem64[stack + frame.tw]
                        mem32[a1 + surface.RoundedBoxSpec.width] = t0:32
                        t0 = mem64[stack + frame.th]
                        mem32[a1 + surface.RoundedBoxSpec.height] = t0:32
                        t0 = 8
                        mem32[a1 + surface.RoundedBoxSpec.radius_px] = t0:32
                        t0 = 0
                        mem32[a1 + surface.RoundedBoxSpec._pad] = t0:32
                        t0 := acc_c
                        movi @t1, 0x00FFFFFF
                        t0 &= t1
                        movi @t1, 0x55000000
                        t0 |= t1
                        mem32[a1 + surface.RoundedBoxSpec.fill_top] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                        mem32[a1 + surface.RoundedBoxSpec.border_color] = acc_c:32
                        movi @t0, 0x66FFFFFF
                        mem32[a1 + surface.RoundedBoxSpec.highlight_color] = t0:32
                        a0 := dst_s
                        invoke surface.draw_bordered_box
                    end

                    // Blit live scaled window thumbnail inset by 6 px
                    addr @t0, pstate.alttab_slots
                    a0:32 = mem32[t0 + idx * 4]
                    if a0 <u pstate.MAX_SURFACES then
                        invoke pstate.slot_ptr
                        slotp := r0
                        t0:32 = mem32[slotp + pstate.SurfaceSlot.in_use]
                        if t0:32 >=u 2 then
                            t0 = mem64[slotp + pstate.SurfaceSlot.act_va]
                            if t0 ~= 0 then
                                t1:32 = mem32[slotp + pstate.SurfaceSlot.act_slot_idx]
                                if t1 ~= 0 then
                                    a0 = mem64[slotp + pstate.SurfaceSlot.act_slot_stride]
                                    t0 += a0
                                end
                                // Preserve window true aspect ratio (letterbox/fit centered inside inset tile box)
                                a0 = mem64[stack + frame.tw]
                                if a0 >u 12 then
                                    a0 -= 12
                                end                                     // max_w
                                a1 = mem64[stack + frame.th]
                                if a1 >u 12 then
                                    a1 -= 12
                                end                                     // max_h
                                t0:32 = mem32[slotp + pstate.SurfaceSlot.act_width]
                                t1:32 = mem32[slotp + pstate.SurfaceSlot.act_height]
                                if t0 == 0 then
                                    t0 = 320
                                end
                                if t1 == 0 then
                                    t1 = 240
                                end
                                a2 := a0
                                a2 *= t1                                // max_w * src_h
                                a3 := a1
                                a3 *= t0                                // max_h * src_w
                                if a2 <=u a3 then
                                    // Width-bound: fit_w = max_w, fit_h = (max_w * src_h) / src_w
                                    addr_stack @a5, frame.bl_spec
                                    mem32[a5 + surface.RetinaBlitSpec.dst_width] = a0:32
                                    a0 := a2
                                    a1 := t0
                                    invoke math.divide_unsigned_64
                                    if r0 == 0 then
                                        r0 = 1
                                    end
                                    addr_stack @a5, frame.bl_spec
                                    mem32[a5 + surface.RetinaBlitSpec.dst_height] = r0:32
                                else
                                    // Height-bound: fit_h = max_h, fit_w = (max_h * src_w) / src_h
                                    addr_stack @a5, frame.bl_spec
                                    mem32[a5 + surface.RetinaBlitSpec.dst_height] = a1:32
                                    a0 := a3
                                    a1 := t1
                                    invoke math.divide_unsigned_64
                                    if r0 == 0 then
                                        r0 = 1
                                    end
                                    addr_stack @a5, frame.bl_spec
                                    mem32[a5 + surface.RetinaBlitSpec.dst_width] = r0:32
                                end

                                addr_stack @a1, frame.bl_spec
                                a4:32 = mem32[a1 + surface.RetinaBlitSpec.dst_width]
                                a5:32 = mem32[a1 + surface.RetinaBlitSpec.dst_height]
                                t0 = mem64[slotp + pstate.SurfaceSlot.act_va]
                                t1:32 = mem32[slotp + pstate.SurfaceSlot.act_slot_idx]
                                if t1 ~= 0 then
                                    a0 = mem64[slotp + pstate.SurfaceSlot.act_slot_stride]
                                    t0 += a0
                                end
                                mem64[a1 + surface.RetinaBlitSpec.src_pixels] = t0
                                t0:32 = mem32[slotp + pstate.SurfaceSlot.act_width]
                                mem32[a1 + surface.RetinaBlitSpec.src_width] = t0:32
                                t0:32 = mem32[slotp + pstate.SurfaceSlot.act_height]
                                mem32[a1 + surface.RetinaBlitSpec.src_height] = t0:32
                                t0:32 = mem32[slotp + pstate.SurfaceSlot.act_stride_bytes]
                                t0 >>= 2
                                mem32[a1 + surface.RetinaBlitSpec.src_stride_px] = t0:32

                                // Center (fit_w=a4, fit_h=a5) inside tile [tx..tx+tw) x [ty..ty+th)
                                t0 = mem64[stack + frame.tw]
                                if t0 >u a4 then
                                    t0 -= a4
                                    t0 >>= 1
                                else
                                    t0 = 0
                                end
                                t1 = mem64[stack + frame.tx]
                                t0 += t1
                                mem32[a1 + surface.RetinaBlitSpec.dst_x] = t0:32

                                t0 = mem64[stack + frame.th]
                                if t0 >u a5 then
                                    t0 -= a5
                                    t0 >>= 1
                                else
                                    t0 = 0
                                end
                                t1 = mem64[stack + frame.ty]
                                t0 += t1
                                mem32[a1 + surface.RetinaBlitSpec.dst_y] = t0:32
                                mem32[a1 + surface.RetinaBlitSpec.dst_width] = a4:32
                                mem32[a1 + surface.RetinaBlitSpec.dst_height] = a5:32
                                t0 = 6
                                mem32[a1 + surface.RetinaBlitSpec.corner_radius] = t0:32
                                t0 = surface.BLIT_FLAG_PREMUL | surface.BLIT_FLAG_BILINEAR
                                mem32[a1 + surface.RetinaBlitSpec.flags] = t0:32
                                t0 = 0
                                mem32[a1 + surface.RetinaBlitSpec._pad] = t0:32
                                a0 := dst_s
                                invoke surface.blit_retina
                            end
                        end
                    end

                    idx += 1
                end
            end
            ret
        end

    // apply_night_light_rect(rx, ry, rw, rh) — zero-allocation integer warmth tint on scanout_va
    align 4
    apply_night_light_rect:
        do
            let rx @ abi.s0, ry @ abi.s1, rw @ abi.s2, rh @ abi.s3, gmul @ abi.s4, bmul @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1

            addr @t0, pstate.comp
            t1:32 = mem32[t0 + pstate.CompositorState.night_light]
            if t1:32 == 0 then
                ret
            end
            if a2 == 0 then
                ret
            end
            if a3 == 0 then
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, align 16
                rx:32 := a0:32
                ry:32 := a1:32
                rw:32 := a2:32
                rh:32 := a3:32

                if t1 >u 100 then
                    t1 = 100
                end
                // gmul = 256 - (strength * 36) / 100
                a0 := t1
                a1 = 36
                a0 *= a1
                a1 = 100
                invoke math.divide_unsigned_64
                gmul = 256
                gmul -= r0

                // bmul = 256 - (strength * 116) / 100
                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.night_light]
                if a0 >u 100 then
                    a0 = 100
                end
                a1 = 116
                a0 *= a1
                a1 = 100
                invoke math.divide_unsigned_64
                bmul = 256
                bmul -= r0

                addr @t0, pstate.comp
                a4:32 = mem32[t0 + pstate.CompositorState.screen_stride_bytes]
                a0 = mem64[t0 + pstate.CompositorState.scanout_va]
                a1 := ry
                a1 *= a4
                a2 := rx
                a2 <<= 2
                a1 += a2
                a0 += a1

                a5 = 0                      // row counter
                while a5 <u rh do
                    a1 = 0                  // col counter
                    while a1 <u rw do
                        a2:32 = mem32[a0 + a1 * 4]
                        // Keep alpha + red (upper 16 bits), warm-scale green and blue
                        a3 := a2
                        movi @t0, 0xFFFF0000
                        a3 &= t0

                        t0 := a2
                        t0 >>= 8
                        t0 &= 0xFF
                        t0 *= gmul
                        t0 >>= 8
                        t0 <<= 8
                        a3 |= t0

                        t0 := a2
                        t0 &= 0xFF
                        t0 *= bmul
                        t0 >>= 8
                        a3 |= t0

                        mem32[a0 + a1 * 4] = a3:32
                        a1 += 1
                    end
                    a0 += a4
                    a5 += 1
                end
            end
            ret
        end

    // composite_dirty_rect(rect_ptr: *RectU32)
    // Restores wallpaper inside rect, paints all layers in strict Z order (with snap preview,
    // dialog modal scrim, Alt+Tab overlay, drag ghost), composites cursor & applies Night Light.
    align 4
    composite_dirty_rect:
        do
            let rptr @ abi.s0, rx @ abi.s1, ry @ abi.s2, rw @ abi.s3, rh @ abi.s4, cnt @ abi.s5
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
            frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(surf: u8[blit.BlitSurface.SIZE], bl_spec: u8[surface.RetinaBlitSpec.SIZE], box_spec: u8[surface.RoundedBoxSpec.SIZE], pass: u64, i: u64, j: u64, act_ws: u64, snap_drawn: u64, cur_slot_idx: u64, sc_q: u64, px_x: u64, px_y: u64, px_w: u64), align 16
                rptr := a0
                rx:32 = mem32[rptr + devt.RectU32.x]
                ry:32 = mem32[rptr + devt.RectU32.y]
                rw:32 = mem32[rptr + devt.RectU32.w]
                rh:32 = mem32[rptr + devt.RectU32.h]
                if rw == 0 then
                    goto .done
                end
                if rh == 0 then
                    goto .done
                end

                // 1. Restore wallpaper pixels inside dirty rect
                a0 := rx
                a1 := ry
                a2 := rw
                a3 := rh
                invoke restore_wallpaper_rect

                // 2. Init BlitSurface clipped to [rx, ry, rx+rw, ry+rh)
                addr @t0, pstate.comp
                addr_stack @a0, frame.surf
                a1 = mem64[t0 + pstate.CompositorState.scanout_va]
                a2:32 = mem32[t0 + pstate.CompositorState.screen_w]
                a3:32 = mem32[t0 + pstate.CompositorState.screen_h]
                a4:32 = mem32[t0 + pstate.CompositorState.screen_w]
                invoke blit.blit_surface_init

                addr_stack @a0, frame.surf
                a1 := rx
                a2 := ry
                a3 := rx
                a3 += rw
                a4 := ry
                a4 += rh
                invoke blit.blit_set_clip

                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.active_workspace]
                mem64[stack + frame.act_ws] = a0
                a0:32 = mem32[t0 + pstate.CompositorState.scale_q16]
                mem64[stack + frame.sc_q] = a0
                t1 = 0
                mem64[stack + frame.snap_drawn] = t1
                a1:32 = mem32[t0 + pstate.CompositorState.overview_active]
                if a1:32 ~= 0 then
                    addr_stack @a0, frame.surf
                    invoke composite_overview
                    // Keep Wingull top bar (visible ANCHOR_TOP ROLE_PANEL) rendered on top of Multitasking View!
                    a0 = 0
                    mem64[stack + frame.i] = a0
                    while a0 <u pstate.MAX_SURFACES do
                        invoke pstate.slot_ptr
                        t1:32 = mem32[r0 + pstate.SurfaceSlot.in_use]
                        if t1:32 >=u 2 then
                            t1:32 = mem32[r0 + pstate.SurfaceSlot.role]
                            if t1:32 == proto.ROLE_PANEL then
                                t1:32 = mem32[r0 + pstate.SurfaceSlot.panel_visible]
                                if t1:32 ~= 0 then
                                    t1:32 = mem32[r0 + pstate.SurfaceSlot.anchor]
                                    if t1:32 == proto.ANCHOR_TOP then
                                        a1 := r0
                                        addr_stack @a0, frame.surf
                                        invoke composite_surface_slot
                                    end
                                end
                            end
                        end
                        a0 = mem64[stack + frame.i]
                        a0 += 1
                        mem64[stack + frame.i] = a0
                    end
                    goto .draw_cursor
                end

                // 3. Normal desktop painter order (5 passes):
                //    pass 0: ROLE_WINDOW on active_workspace (Z-sorted, skipping STATE_MINIMIZED) + snap ghost behind dragged window
                //    pass 1: ROLE_DIALOG on active_workspace (Z-sorted) + modal scrim over parent window
                //    pass 2: ROLE_PANEL (ANCHOR_TOP / ANCHOR_BOTTOM, panel_visible != 0)
                //    pass 3: ROLE_POPOVER
                //    pass 4: ROLE_PANEL (ANCHOR_OVERLAY, panel_visible != 0)
                t0 = 0
                mem64[stack + frame.pass] = t0
                while t0 <u 5 do
                    cnt = 0
                    a0 = 0
                    mem64[stack + frame.i] = a0
                    while a0 <u pstate.MAX_SURFACES do
                        invoke pstate.slot_ptr
                        t1:32 = mem32[r0 + pstate.SurfaceSlot.in_use]
                        if t1:32 >=u 2 then
                            a1:32 = mem32[r0 + pstate.SurfaceSlot.role]
                            a2 = mem64[stack + frame.pass]
                            a3 = 0
                            if a2 == 0 then
                                if a1:32 == proto.ROLE_WINDOW then
                                    t1:32 = mem32[r0 + pstate.SurfaceSlot.workspace]
                                    a4 = mem64[stack + frame.act_ws]
                                    if t1:32 == a4:32 then
                                        t1:32 = mem32[r0 + pstate.SurfaceSlot.states]
                                        t1 &= proto.STATE_MINIMIZED
                                        if t1 == 0 then
                                            a3 = 1
                                        end
                                    end
                                end
                            elseif a2 == 1 then
                                if a1:32 == proto.ROLE_DIALOG then
                                    t1:32 = mem32[r0 + pstate.SurfaceSlot.workspace]
                                    a4 = mem64[stack + frame.act_ws]
                                    if t1:32 == a4:32 then
                                        a3 = 1
                                    end
                                end
                            elseif a2 == 2 then
                                if a1:32 == proto.ROLE_PANEL then
                                    t1:32 = mem32[r0 + pstate.SurfaceSlot.panel_visible]
                                    if t1:32 ~= 0 then
                                        t1:32 = mem32[r0 + pstate.SurfaceSlot.anchor]
                                        if t1:32 == proto.ANCHOR_TOP then
                                            a3 = 1
                                        elseif t1:32 == proto.ANCHOR_BOTTOM then
                                            a3 = 1
                                        end
                                    end
                                end
                            elseif a2 == 3 then
                                if a1:32 == proto.ROLE_POPOVER then
                                    a3 = 1
                                end
                            else
                                if a1:32 == proto.ROLE_PANEL then
                                    t1:32 = mem32[r0 + pstate.SurfaceSlot.panel_visible]
                                    if t1:32 ~= 0 then
                                        t1:32 = mem32[r0 + pstate.SurfaceSlot.anchor]
                                        if t1:32 == proto.ANCHOR_OVERLAY then
                                            a3 = 1
                                        end
                                    end
                                end
                            end
                            if a3 ~= 0 then
                                addr @t1, z_order_list
                                a4 = mem64[stack + frame.i]
                                mem32[t1 + cnt * 4] = a4:32
                                cnt += 1
                            end
                        end
                        a0 = mem64[stack + frame.i]
                        a0 += 1
                        mem64[stack + frame.i] = a0
                    end

                    // Insertion sort z_order_list[0..cnt) ascending by SurfaceSlot.z_order
                    a0 = 1
                    while a0 <u cnt do
                        mem64[stack + frame.i] = a0
                        addr @a1, z_order_list
                        a2:32 = mem32[a1 + a0 * 4]
                        a3 := a2
                        movi @t0, pstate.SurfaceSlot.SIZE
                        a3 *= t0
                        addr @t0, pstate.surfaces
                        a3 += t0
                        a3:32 = mem32[a3 + pstate.SurfaceSlot.z_order]

                        a4 := a0
                        while a4 >u 0 do
                            a5 := a4
                            a5 -= 1
                            t0:32 = mem32[a1 + a5 * 4]
                            t1 := t0
                            movi @a0, pstate.SurfaceSlot.SIZE
                            t1 *= a0
                            addr @a0, pstate.surfaces
                            t1 += a0
                            t1:32 = mem32[t1 + pstate.SurfaceSlot.z_order]
                            if t1:32 <=u a3:32 then
                                break
                            end
                            mem32[a1 + a4 * 4] = t0:32
                            a4 -= 1
                        end
                        mem32[a1 + a4 * 4] = a2:32
                        a0 = mem64[stack + frame.i]
                        a0 += 1
                    end

                    // Composite each surface in sorted Z order
                    a0 = 0
                    mem64[stack + frame.j] = a0
                    while a0 <u cnt do
                        addr @t1, z_order_list
                        a0:32 = mem32[t1 + a0 * 4]
                        mem64[stack + frame.cur_slot_idx] = a0

                        // Pass 0: render snap-preview ghost right behind the dragged window!
                        t0 = mem64[stack + frame.pass]
                        if t0 == 0 then
                            addr @t1, pstate.comp
                            a1:32 = mem32[t1 + pstate.CompositorState.grab_mode]
                            if a1:32 == pstate.GRAB_MOVE then
                                a1:32 = mem32[t1 + pstate.CompositorState.snap_preview_mode]
                                if a1:32 ~= pstate.SNAP_NONE then
                                    a1:32 = mem32[t1 + pstate.CompositorState.grab_slot]
                                    if a1:32 == a0:32 then
                                        addr_stack @a0, frame.surf
                                        invoke draw_snap_preview
                                        t1 = 1
                                        mem64[stack + frame.snap_drawn] = t1
                                        a0 = mem64[stack + frame.cur_slot_idx]
                                    end
                                end
                            end
                        elseif t0 == 1 then
                            // Pass 1 (ROLE_DIALOG): draw subtle modal scrim over parent window!
                            invoke pstate.slot_ptr
                            a0:32 = mem32[r0 + pstate.SurfaceSlot.parent_id]
                            if a0 ~= 0 then
                                invoke pstate.find_slot_by_id
                                if r0 >=s 0 then
                                    a0 := r0
                                    invoke pstate.slot_ptr
                                    a5 := r0
                                    a0:32 = mem32[a5 + pstate.SurfaceSlot.x]
                                    if_arch x86
                                        movsxd @a0, @a0:32
                                    elseif_arch aarch64
                                        sxtw @a0, @a0:32
                                    end
                                    a1 = mem64[stack + frame.sc_q]
                                    invoke math.scale_q16
                                    addr @t0, pstate.comp
                                    t1:32 = mem32[t0 + pstate.CompositorState.ws_slide_px]
                                    if_arch x86
                                        movsxd @t1, @t1:32
                                    elseif_arch aarch64
                                        sxtw @t1, @t1:32
                                    end
                                    r0 += t1
                                    mem64[stack + frame.px_x] = r0

                                    a0:32 = mem32[a5 + pstate.SurfaceSlot.y]
                                    if_arch x86
                                        movsxd @a0, @a0:32
                                    elseif_arch aarch64
                                        sxtw @a0, @a0:32
                                    end
                                    a1 = mem64[stack + frame.sc_q]
                                    invoke math.scale_q16
                                    mem64[stack + frame.px_y] = r0

                                    a0:32 = mem32[a5 + pstate.SurfaceSlot.width]
                                    a1 = mem64[stack + frame.sc_q]
                                    invoke math.scale_q16_min1
                                    mem64[stack + frame.px_w] = r0

                                    a0:32 = mem32[a5 + pstate.SurfaceSlot.height]
                                    a1 = mem64[stack + frame.sc_q]
                                    invoke math.scale_q16_min1
                                    a4 := r0

                                    addr_stack @a0, frame.surf
                                    a1 = mem64[stack + frame.px_x]
                                    a2 = mem64[stack + frame.px_y]
                                    a3 = mem64[stack + frame.px_w]
                                    movi @a5, 0x55000000
                                    invoke blit.blend_straight_rect
                                end
                            end
                            a0 = mem64[stack + frame.cur_slot_idx]
                        end

                        invoke pstate.slot_ptr
                        a1 := r0
                        addr_stack @a0, frame.surf
                        invoke composite_surface_slot
                        a0 = mem64[stack + frame.j]
                        a0 += 1
                        mem64[stack + frame.j] = a0
                    end

                    // Fallback if snap_preview_mode active & grab_slot wasn't painted in pass 0
                    t0 = mem64[stack + frame.pass]
                    if t0 == 0 then
                        t1 = mem64[stack + frame.snap_drawn]
                        if t1 == 0 then
                            addr @t1, pstate.comp
                            a1:32 = mem32[t1 + pstate.CompositorState.snap_preview_mode]
                            if a1:32 ~= pstate.SNAP_NONE then
                                addr_stack @a0, frame.surf
                                invoke draw_snap_preview
                            end
                        end
                    end

                    t0 = mem64[stack + frame.pass]
                    t0 += 1
                    mem64[stack + frame.pass] = t0
                end

                // 3b. Alt+Tab frosted-glass window switcher overlay (on top of desktop & panels)
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.alttab_active]
                if t1:32 ~= 0 then
                    addr_stack @a0, frame.surf
                    invoke draw_alttab_overlay
                end

                // 3c. Inter-process Drag-and-Drop ghost pill under CURSOR_COPY
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.grab_mode]
                if t1:32 == pstate.GRAB_DRAG then
                    a0:32 = mem32[t0 + pstate.CompositorState.accent]
                    a1 = color.SHADE_500
                    invoke color.accent_shade
                    a2 := r0
                    addr @t0, pstate.comp
                    a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                    a0 += 14
                    a1:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                    a1 += 14
                    addr_stack @a3, frame.box_spec
                    mem32[a3 + surface.RoundedBoxSpec.x] = a0:32
                    mem32[a3 + surface.RoundedBoxSpec.y] = a1:32
                    t1 = 36
                    mem32[a3 + surface.RoundedBoxSpec.width] = t1:32
                    t1 = 22
                    mem32[a3 + surface.RoundedBoxSpec.height] = t1:32
                    t1 = 6
                    mem32[a3 + surface.RoundedBoxSpec.radius_px] = t1:32
                    t1 = 0
                    mem32[a3 + surface.RoundedBoxSpec._pad] = t1:32
                    t0 := a2
                    movi @t1, 0x00FFFFFF
                    t0 &= t1
                    movi @t1, 0xCC000000
                    t0 |= t1
                    mem32[a3 + surface.RoundedBoxSpec.fill_top] = t0:32
                    mem32[a3 + surface.RoundedBoxSpec.fill_bottom] = t0:32
                    movi @t1, 0xFFFFFFFF
                    mem32[a3 + surface.RoundedBoxSpec.border_color] = t1:32
                    movi @t1, 0x66FFFFFF
                    mem32[a3 + surface.RoundedBoxSpec.highlight_color] = t1:32
                    addr_stack @a0, frame.surf
                    a1 := a3
                    invoke surface.draw_bordered_box
                end

            .draw_cursor:
                // 4. Composite active cached GVEC vector cursor (hotspot-adjusted)
                addr @t0, pstate.comp
                t1 = mem64[t0 + pstate.CompositorState.active_cursor_ptr]
                if t1 ~= 0 then
                    addr_stack @a1, frame.bl_spec
                    mem64[a1 + surface.RetinaBlitSpec.src_pixels] = t1
                    t1:32 = mem32[t0 + pstate.CompositorState.cursor_w]
                    mem32[a1 + surface.RetinaBlitSpec.src_width] = t1:32
                    mem32[a1 + surface.RetinaBlitSpec.dst_width] = t1:32
                    t1:32 = mem32[t0 + pstate.CompositorState.cursor_h]
                    mem32[a1 + surface.RetinaBlitSpec.src_height] = t1:32
                    mem32[a1 + surface.RetinaBlitSpec.dst_height] = t1:32
                    t1 = pstate.CURSOR_MAX_PX
                    mem32[a1 + surface.RetinaBlitSpec.src_stride_px] = t1:32

                    a2:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                    a3:32 = mem32[t0 + pstate.CompositorState.cursor_hot_x]
                    if_arch x86
                        movsxd @a2, @a2:32
                        movsxd @a3, @a3:32
                    elseif_arch aarch64
                        sxtw @a2, @a2:32
                        sxtw @a3, @a3:32
                    end
                    a2 -= a3
                    mem32[a1 + surface.RetinaBlitSpec.dst_x] = a2:32

                    a2:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                    a3:32 = mem32[t0 + pstate.CompositorState.cursor_hot_y]
                    if_arch x86
                        movsxd @a2, @a2:32
                        movsxd @a3, @a3:32
                    elseif_arch aarch64
                        sxtw @a2, @a2:32
                        sxtw @a3, @a3:32
                    end
                    a2 -= a3
                    mem32[a1 + surface.RetinaBlitSpec.dst_y] = a2:32

                    t1 = 0
                    mem32[a1 + surface.RetinaBlitSpec.corner_radius] = t1:32
                    t1 = surface.BLIT_FLAG_PREMUL
                    mem32[a1 + surface.RetinaBlitSpec.flags] = t1:32
                    t1 = 0
                    mem32[a1 + surface.RetinaBlitSpec._pad] = t1:32
                    addr_stack @a0, frame.surf
                    invoke surface.blit_retina
                end

                // 5. Night Light warmth filter (skipped at zero cost when night_light == 0)
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.night_light]
                if t1:32 ~= 0 then
                    a0 := rx
                    a1 := ry
                    a2 := rw
                    a3 := rh
                    invoke apply_night_light_rect
                end
            .done:
            end
            ret
        end

    // flush_client_frame_events() — sends EVENT_FRAME_SHOWN + EVENT_BUFFER_RELEASED strictly AFTER compose
    align 4
    flush_client_frame_events:
        do
            let i @ abi.s0, slotp @ abi.s1, now_ns @ abi.s2
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
            frame save abi.lr, abi.s0, abi.s1, abi.s2, locals(fev: u8[proto.FrameEvent.SIZE]), align 16
                invoke usys.u_clock_monotonic
                now_ns := r0

                i = 0
                while i <u pstate.MAX_SURFACES do
                    a0 := i
                    invoke pstate.slot_ptr
                    slotp := r0
                    t0:32 = mem32[slotp + pstate.SurfaceSlot.in_use]
                    if t0:32 >=u 2 then
                        t0:32 = mem32[slotp + pstate.SurfaceSlot.pending_notify]
                        if t0:32 ~= 0 then
                            t1 = 0
                            mem32[slotp + pstate.SurfaceSlot.pending_notify] = t1:32

                            addr_stack @t0, frame.fev
                            t1 = proto.EVENT_FRAME_SHOWN
                            mem16[t0 + proto.Header.kind] = t1
                            t1 = 0
                            mem16[t0 + proto.Header.flags] = t1
                            t1 = proto.FrameEvent.SIZE
                            mem32[t0 + proto.Header.size] = t1:32
                            t1:32 = mem32[slotp + pstate.SurfaceSlot.last_frame_serial]
                            mem32[t0 + proto.Header.serial] = t1:32
                            t1:32 = mem32[slotp + pstate.SurfaceSlot.act_slot_idx]
                            mem32[t0 + proto.Header.aux] = t1:32
                            mem64[t0 + proto.FrameEvent.timestamp_ns] = now_ns

                            a0 = mem64[slotp + pstate.SurfaceSlot.channel]
                            addr_stack @a1, frame.fev
                            a2 = proto.FrameEvent.SIZE
                            invoke pstate.send_channel_bytes

                            addr_stack @t0, frame.fev
                            t1 = proto.EVENT_BUFFER_RELEASED
                            mem16[t0 + proto.Header.kind] = t1
                            a0 = mem64[slotp + pstate.SurfaceSlot.channel]
                            addr_stack @a1, frame.fev
                            a2 = proto.FrameEvent.SIZE
                            invoke pstate.send_channel_bytes
                        end
                    end
                    i += 1
                end
            end
            ret
        end

    // compose_and_present() — composites dirty regions, notifies clients, submits 2-credit IO_OP_PRESENT
    align 4
    compose_and_present:
        do
            let rcnt @ abi.s0, idx @ abi.s1
            let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
            let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0, t1 @ abi.t1

            addr @t0, pstate.comp
            t1:32 = mem32[t0 + pstate.CompositorState.needs_compose]
            if t1:32 == 0 then
                ret
            end
            t1:32 = mem32[t0 + pstate.CompositorState.present_in_flight]
            if t1:32 ~= 0 then
                ret
            end

            frame save abi.lr, abi.s0, abi.s1, align 16
                // Ensure active dynamic GVEC cursor sprite matches current hover/grab state & scale
                invoke pstate.resolve_effective_cursor
                a0 := r0
                invoke ensure_cursor_rendered

                // Include previous & new cursor (and drag ghost) rects if not doing full repaint
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.full_repaint]
                if t1:32 == 0 then
                    t1:32 = mem32[t0 + pstate.CompositorState.cursor_drawn_valid]
                    if t1:32 ~= 0 then
                        a0:32 = mem32[t0 + pstate.CompositorState.cursor_drawn_x]
                        a1:32 = mem32[t0 + pstate.CompositorState.cursor_drawn_y]
                        a2:32 = mem32[t0 + pstate.CompositorState.cursor_drawn_w]
                        a3:32 = mem32[t0 + pstate.CompositorState.cursor_drawn_h]
                        invoke pstate.add_dirty_px
                    end
                    addr @t0, pstate.comp
                    a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                    a4:32 = mem32[t0 + pstate.CompositorState.cursor_hot_x]
                    if_arch x86
                        movsxd @a0, @a0:32
                        movsxd @a4, @a4:32
                    elseif_arch aarch64
                        sxtw @a0, @a0:32
                        sxtw @a4, @a4:32
                    end
                    a0 -= a4
                    a1:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                    a4:32 = mem32[t0 + pstate.CompositorState.cursor_hot_y]
                    if_arch x86
                        movsxd @a1, @a1:32
                        movsxd @a4, @a4:32
                    elseif_arch aarch64
                        sxtw @a1, @a1:32
                        sxtw @a4, @a4:32
                    end
                    a1 -= a4
                    a2:32 = mem32[t0 + pstate.CompositorState.cursor_w]
                    a3:32 = mem32[t0 + pstate.CompositorState.cursor_h]
                    invoke pstate.add_dirty_px

                    addr @t0, pstate.comp
                    t1:32 = mem32[t0 + pstate.CompositorState.drag_ghost_valid]
                    if t1:32 ~= 0 then
                        a0:32 = mem32[t0 + pstate.CompositorState.drag_ghost_x]
                        a1:32 = mem32[t0 + pstate.CompositorState.drag_ghost_y]
                        a2 = 40
                        a3 = 26
                        invoke pstate.add_dirty_px
                    end
                    addr @t0, pstate.comp
                    t1:32 = mem32[t0 + pstate.CompositorState.grab_mode]
                    if t1:32 == pstate.GRAB_DRAG then
                        a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                        a0 += 12
                        a1:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                        a1 += 12
                        a2 = 40
                        a3 = 26
                        invoke pstate.add_dirty_px
                    end
                end

                // Build final present_rects[0..rcnt)
                addr @t0, pstate.comp
                t1:32 = mem32[t0 + pstate.CompositorState.full_repaint]
                if t1:32 ~= 0 then
                    rcnt = 1
                    addr @a0, present_rects
                    t1 = 0
                    mem32[a0 + devt.RectU32.x] = t1:32
                    mem32[a0 + devt.RectU32.y] = t1:32
                    t1:32 = mem32[t0 + pstate.CompositorState.screen_w]
                    mem32[a0 + devt.RectU32.w] = t1:32
                    t1:32 = mem32[t0 + pstate.CompositorState.screen_h]
                    mem32[a0 + devt.RectU32.h] = t1:32
                else
                    rcnt:32 = mem32[t0 + pstate.CompositorState.dirty_count]
                    if rcnt == 0 then
                        t1 = 0
                        mem32[t0 + pstate.CompositorState.needs_compose] = t1:32
                        goto .done
                    end
                    if rcnt >u pstate.MAX_DIRTY_RECTS then
                        rcnt = 1
                        addr @a0, present_rects
                        t1 = 0
                        mem32[a0 + devt.RectU32.x] = t1:32
                        mem32[a0 + devt.RectU32.y] = t1:32
                        t1:32 = mem32[t0 + pstate.CompositorState.screen_w]
                        mem32[a0 + devt.RectU32.w] = t1:32
                        t1:32 = mem32[t0 + pstate.CompositorState.screen_h]
                        mem32[a0 + devt.RectU32.h] = t1:32
                    else
                        a0 := t0
                        a0 += pstate.CompositorState.dirty_rects
                        addr @a1, present_rects
                        a2 := rcnt
                        a2 <<= 4
                        a3 = 0
                        while a3 <u a2 do
                            t1 = mem64[a0 + a3]
                            mem64[a1 + a3] = t1
                            a3 += 8
                        end
                    end
                end

                // Composite each dirty rect into scanout_va
                idx = 0
                while idx <u rcnt do
                    a0 := idx
                    a0 <<= 4
                    addr @t0, present_rects
                    a0 += t0
                    invoke composite_dirty_rect
                    idx += 1
                end

                // Record hotspot-adjusted drawn cursor rect & drag ghost rect
                addr @t0, pstate.comp
                a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                a1:32 = mem32[t0 + pstate.CompositorState.cursor_hot_x]
                if_arch x86
                    movsxd @a0, @a0:32
                    movsxd @a1, @a1:32
                elseif_arch aarch64
                    sxtw @a0, @a0:32
                    sxtw @a1, @a1:32
                end
                a0 -= a1
                mem32[t0 + pstate.CompositorState.cursor_drawn_x] = a0:32

                a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                a1:32 = mem32[t0 + pstate.CompositorState.cursor_hot_y]
                if_arch x86
                    movsxd @a0, @a0:32
                    movsxd @a1, @a1:32
                elseif_arch aarch64
                    sxtw @a0, @a0:32
                    sxtw @a1, @a1:32
                end
                a0 -= a1
                mem32[t0 + pstate.CompositorState.cursor_drawn_y] = a0:32

                t1:32 = mem32[t0 + pstate.CompositorState.cursor_w]
                mem32[t0 + pstate.CompositorState.cursor_drawn_w] = t1:32
                t1:32 = mem32[t0 + pstate.CompositorState.cursor_h]
                mem32[t0 + pstate.CompositorState.cursor_drawn_h] = t1:32
                t1 = 1
                mem32[t0 + pstate.CompositorState.cursor_drawn_valid] = t1:32

                t1:32 = mem32[t0 + pstate.CompositorState.grab_mode]
                if t1:32 == pstate.GRAB_DRAG then
                    a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_x]
                    a0 += 12
                    mem32[t0 + pstate.CompositorState.drag_ghost_x] = a0:32
                    a0:32 = mem32[t0 + pstate.CompositorState.pointer_px_y]
                    a0 += 12
                    mem32[t0 + pstate.CompositorState.drag_ghost_y] = a0:32
                    t1 = 1
                    mem32[t0 + pstate.CompositorState.drag_ghost_valid] = t1:32
                else
                    t1 = 0
                    mem32[t0 + pstate.CompositorState.drag_ghost_valid] = t1:32
                end

                // Send EVENT_FRAME_SHOWN + EVENT_BUFFER_RELEASED strictly AFTER compose finished reading VMOs
                invoke flush_client_frame_events

                // Build PresentReq & IoSubmitEntry for 2-credit IO_OP_PRESENT
                addr @a0, present_req
                a1 = 0
                t0 = 0
                while a1 <u devt.PresentReq.SIZE do
                    mem64[a0 + a1] = t0
                    a1 += 8
                end
                addr @t0, pstate.comp
                t1 = mem64[t0 + pstate.CompositorState.scanout_backing_id]
                mem64[a0 + devt.PresentReq.backing_id] = t1
                t1:32 = mem32[t0 + pstate.CompositorState.screen_w]
                mem32[a0 + devt.PresentReq.width] = t1:32
                t1:32 = mem32[t0 + pstate.CompositorState.screen_h]
                mem32[a0 + devt.PresentReq.height] = t1:32
                t1:32 = mem32[t0 + pstate.CompositorState.screen_stride_bytes]
                mem32[a0 + devt.PresentReq.stride_bytes] = t1:32
                t1 = devt.FMT_XRGB8888
                mem16[a0 + devt.PresentReq.format] = t1

                t1 = mem64[t0 + pstate.CompositorState.present_seq]
                t1 += 1
                mem64[t0 + pstate.CompositorState.present_seq] = t1
                mem64[a0 + devt.PresentReq.present_id] = t1
                addr @t1, present_rects
                mem64[a0 + devt.PresentReq.damage_ptr] = t1
                mem32[a0 + devt.PresentReq.damage_count] = rcnt:32

                addr @a1, present_sqe
                a2 = 0
                t1 = 0
                while a2 <u ipc.IoSubmitEntry.SIZE do
                    mem64[a1 + a2] = t1
                    a2 += 8
                end
                t1 = pstate.KEY_PRESENT
                mem64[a1 + ipc.IoSubmitEntry.user_key] = t1
                movi @t1, pstate.HANDLE_DISPLAY
                mem64[a1 + ipc.IoSubmitEntry.target] = t1
                t1 = ipc.IO_OP_PRESENT
                mem16[a1 + ipc.IoSubmitEntry.opcode] = t1
                mem64[a1 + ipc.IoSubmitEntry.buf_off] = a0

                a0 = sc.SYS_PORT_SUBMIT_BATCH
                addr @t0, pstate.comp
                a1 = mem64[t0 + pstate.CompositorState.port_h]
                addr @a2, present_sqe
                a3 = 1
                a4 = 0
                a5 = 0
                invoke usys.u_syscall5
                if r0 == 1 then
                    addr @t0, pstate.comp
                    t1 = 1
                    mem32[t0 + pstate.CompositorState.present_in_flight] = t1:32
                    t1 = 0
                    mem32[t0 + pstate.CompositorState.needs_compose] = t1:32
                    mem32[t0 + pstate.CompositorState.full_repaint] = t1:32
                    mem32[t0 + pstate.CompositorState.dirty_count] = t1:32
                else
                    // Backpressure (e.g. ERR_AGAIN when < 2 CQ credits): arm 8 ms retry timer
                    addr @t0, pstate.comp
                    t1:32 = mem32[t0 + pstate.CompositorState.retry_timer_armed]
                    if t1:32 == 0 then
                        invoke usys.u_clock_monotonic
                        a2 := r0
                        movi @t1, RETRY_DELAY_NS
                        a2 += t1
                        a0 = sc.SYS_PORT_TIMER
                        addr @t0, pstate.comp
                        a1 = mem64[t0 + pstate.CompositorState.port_h]
                        a3 = pstate.KEY_RETRY_TIMER
                        a4 = 0
                        a5 = 0
                        invoke usys.u_syscall5
                        if r1 == err.OK then
                            addr @t0, pstate.comp
                            t1 = 1
                            mem32[t0 + pstate.CompositorState.retry_timer_armed] = t1:32
                        end
                    end
                end
            .done:
            end
            ret
        end

end
