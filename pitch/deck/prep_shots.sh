#!/usr/bin/env bash
# Кадры игры (PNG 1920×1080 из tools/shots_k*.json и shots_intro2.json) → JPEG для презентации.
#   bash pitch/deck/prep_shots.sh <папка с PNG>
set -e
SRC="$1"; OUT="$(cd "$(dirname "$0")" && pwd)/shots"; mkdir -p "$OUT"
big() { ffmpeg -v error -y -i "$SRC/$2.png" -vf "scale=1600:900:flags=lanczos" -q:v 3 "$OUT/$1.jpg"; }
thumb() { ffmpeg -v error -y -i "$SRC/$2.png" -vf "scale=800:450:flags=lanczos" -q:v 4 "$OUT/$1.jpg"; }
big s_menu k7_menu; big s_eye m_00; big s_point m_02; big s_meet m_09; big s_mine m_11
big s_err1 m_12; big s_err2 m_14; big s_laugh m_16; big s_select m_07; big s_volt m_08
big s_cover k7_r_cover; big s_carry k7_r_carry; big s_note k7_r_note; big s_succ k7_r_succ; big s_tv k7_r_tv
big s_stars k5_fl_stars; big s_room k1_over; big s_low k1_low; big s_map k1_map_lamp; big s_hover k2_hb9
big s_hover2 k2_hb5; big s_hover3 k2_hb2; big s_train k6_t3; big s_zip k6_z2; big s_exc k6_exc3
big s_pc k8_k3; big s_car k6_c6; big s_bed k1_bed; big s_window k1_window
big s_burn k9_burn4; big s_dim k9_dim4; big s_rings k7_r_rings; big s_glitch m_13; big s_iskra m_06
big s_tvon k10_fix
thumb d_remote k7_r_succ; thumb d_flashlight k5_fl_w; thumb d_nightlight k5_nl_w; thumb d_lamp k8_lamp_w
thumb d_speaker k5_spk_w; thumb d_rc k5_rc_w; thumb d_console k5_con_w; thumb d_garland k5_gar_w; thumb d_clock k5_clk_w
du -sh "$OUT"; ls "$OUT" | wc -l
