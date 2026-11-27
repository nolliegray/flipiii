-- flipiii v1.0.0

local ins, rem = table.insert, table.remove
local max, min, flr, rnd, abs = math.max, math.min, math.floor, math.random, math.abs

local playing, act_pg = false, 0
local bpm, clk_src, send_midi_clk, swing = 120, 1, true, 50
local clk_divs, ext_div = {1, 2, 4, 8, 16}, 1
local step_speed, sys_t, ext_tick, last_beat_t, ext_beats, taps = (60 / bpm) / 4, 0, 0, 0, 0, {}
local midi_in, midi_focus, midi_sel_row, midi_sel_col = 0, 2, 3, 16
local glb_vel, glb_gate, root_note = 96, 50, 60

local VEL_VALS = {18, 36, 54, 72, 91, 109, 127}
local GATE_VALS = {12, 25, 38, 50, 65, 80, 100}
local CC_SLEW = {0, 16, 33, 50, 66, 83, 100}
local TRK_DIVS, DIV_BR = {1, 2, 4, 8}, {4, 7, 11, 15}
local CC_MAP = {[102]=1, [103]=2, [104]=6, [105]=7, [106]=8, [107]=9, [108]=10, [109]=11, [110]=12, [111]=16}
local cc_st = {}
local MASK_UI = {
  [0]={1,8}, [1]={2,7}, [2]={2,8}, [3]={3,7}, [4]={3,8}, [5]={4,8},
  [6]={5,7}, [7]={5,8}, [8]={6,7}, [9]={6,8}, [10]={7,7}, [11]={7,8}
}

local step_ct, chained, flipped = 0, 0, false
local corrupt_sel, corr_sel_h = {true, true}, {false, false}
local corr_held_x, corr_target, corr_press_t, corr_slewing = nil, nil, 0, false
local play_blink_t, buf_blink_t = 0, 0
local act_pset, pset_h, pset_blink_n, pset_blink_t = nil, nil, nil, 0
local holds, H_CFG = {}, {}
local p_btns = {{3, 1}, {4, 3}, {14, 4}, {15, 5}}
local grid_dirty = true
function redraw() grid_dirty = true end

local font = {
  [48]="011101101101110", [49]="010110010010111", [50]="110001111100111", [51]="110001111001111", [52]="101101111001001",
  [53]="111100111001110", [54]="011100111101111", [55]="111001010010010", [56]="011101111101110", [57]="111101111001110",
  [69]="111100110100111", [88]="101101010101101", [84]="111010010010010", [37]="101001010100101", [65]="011101111101101",
  [76]="100100100100111", [79]="011101101101110", [70]="111100111100100", [81]="011101101111010", [83]="011100010001110"
}
local ch_strs = {[-1]="OFF", [0]="ALL"}
for i = 1, 16 do ch_strs[i] = tostring(i) end

local function upd_prob(t)
  local c = clamp(t.corrupt, 0, 100)
  t.val_prob = (c <= 50) and flr(c + 0.5) or 50
  t.bit_prob = (c <= 50) and 0 or flr((c - 50) + 0.5)
end

local function rebuild_pool(src, vals)
  local out = {}
  for i = 1, #vals do if src[i] then ins(out, vals[i]) end end
  return out
end

local function rebuild_notes(t)
  t.note_pool, t.cc_keys = {}, {}
  for deg = 0, 11 do if t.note_mask[deg] then ins(t.cc_keys, deg) end end
  local osum, ocnt = 0, 0
  for oct = -3, 3 do
    if t.act_octs[oct] then
      osum, ocnt = osum + oct, ocnt + 1
      for _, deg in ipairs(t.cc_keys) do ins(t.note_pool, oct * 12 + deg) end
    end
  end
  t.cc_off = (ocnt > 0) and flr((osum / ocnt) * 16 + 0.5) or 0
end

local function init_track_defaults(t, empty)
  t.len, t.lock, t.corrupt, t.div_idx, t.div_ct, t.tie = 16, 0, 75, 1, 0, false
  t.flip_z, t.pend_flip = false, false
  t.last_cc, t.cc_cur, t.cc_tgt, t.cc_spd, t.act_s, t.act_cc_k = nil, 0, nil, 0, nil, nil
  t.act_gates = {false, false, false, true, true, false, true}
  t.act_vels = {false, false, true, true, true, false, false}
  t.act_octs = {[-3]=false, [-2]=false, [-1]=true, [0]=true, [1]=false, [2]=false, [3]=false}
  t.note_mask, t.reg = {}, {}
  for d = 0, 11 do t.note_mask[d] = true end
  for x = 1, 16 do t.reg[x] = empty and {b = 0, v = 0} or {b = rnd(0, 1), v = rnd(0, 255)} end
  upd_prob(t)
  rebuild_notes(t)
  t.vel_pool = rebuild_pool(t.act_vels, VEL_VALS)
  t.gate_pool = rebuild_pool(t.act_gates, GATE_VALS)
  t.slew_pool = rebuild_pool(t.act_gates, CC_SLEW)
end

local tracks, pulses, pulse_h = {}, {}, {}
for i = 1, 2 do
  tracks[i] = {mode = 0, ch = 1, act = nil, act_ch = 1, off_m = nil}
  init_track_defaults(tracks[i], true)
end
for i, n in ipairs({46, 42, 38, 36}) do
  pulses[i] = {note = n, ch = 10, trigs = {}, act = nil, and_fired = false}
end

local function init_pulses()
  for d = 1, 4 do
    local p = pulses[d]
    p.and_fired = false
    for x = 1, 16 do p.trigs[x] = 0 end
    if d <= 2 then
      p.trigs[rnd(1, 16)] = 1
    else
      local a = rnd(1, 16)
      p.trigs[a], p.trigs[((a + rnd(1, 15) - 1) % 16) + 1] = 2, 2
    end
  end
end
init_pulses()

local function tx(fn, a, b, ch)
  if ch == -1 then return end
  if ch == 0 then for c = 1, 16 do fn(a, b, c) end else fn(a, b, ch) end
end
local function tx_sys(d1) if _G.midi_tx then _G.midi_tx(d1) end end

local drum_off_m = {}
local function kill_track(i)
  local t = tracks[i]
  if t.off_m then t.off_m:stop() end
  if t.act then tx(midi_note_off, t.act, 0, t.act_ch); t.act = nil end
  t.cc_tgt = nil
end
local function kill_drum_grp(g)
  if drum_off_m[g] then drum_off_m[g]:stop() end
  local lo = (g == 1) and 1 or 3
  for d = lo, lo + 1 do
    if pulses[d].act then tx(midi_note_off, pulses[d].act, 0, pulses[d].ch); pulses[d].act = nil end
  end
end
local function kill_act() kill_track(1); kill_track(2); kill_drum_grp(1); kill_drum_grp(2) end

local function save_pset(n)
  local d = {mi = midi_in, t = {}, p = {}}
  for i = 1, 2 do d.t[i] = {m = tracks[i].mode, c = tracks[i].ch} end
  for i = 1, 4 do d.p[i] = {n = pulses[i].note, c = pulses[i].ch} end
  pset_write(n, d)
  pset_write(100, {id = n})
  act_pset, pset_blink_n, pset_blink_t = n, n, sys_t
end

local function load_pset(n)
  local d = pset_read(n)
  if not d then return end
  kill_act()
  if d.mi ~= nil then midi_in = d.mi end
  if d.t then
    for i = 1, 2 do
      if d.t[i] then tracks[i].mode, tracks[i].ch, tracks[i].last_cc = d.t[i].m or 0, d.t[i].c or 1, nil end
    end
  end
  if d.p then
    for i = 1, 4 do
      if d.p[i] then pulses[i].note, pulses[i].ch = d.p[i].n or pulses[i].note, d.p[i].c or 10 end
    end
  end
  act_pset = n
  pset_write(100, {id = n})
end

pset_init("flipiii")
local last_p = pset_read(100)
if last_p and last_p.id then load_pset(last_p.id) end

local buf = {chained = 0, flipped = false, tracks = {{len = 16, reg = {}}, {len = 16, reg = {}}}}
local function copy_reg(dst, src)
  for x = 1, 16 do dst[x] = {b = src[x].b, v = src[x].v} end
end
local function save_buf()
  buf.chained, buf.flipped = chained, flipped
  for i = 1, 2 do buf.tracks[i].len = tracks[i].len; copy_reg(buf.tracks[i].reg, tracks[i].reg) end
end
local function recall_buf()
  kill_act()
  chained, flipped, step_ct, ext_tick = buf.chained, buf.flipped, 0, 0
  for i = 1, 2 do
    local t = tracks[i]
    t.len, t.div_ct, t.last_cc = buf.tracks[i].len, 0, nil
    copy_reg(t.reg, buf.tracks[i].reg)
  end
end
save_buf()

local function eff_bpm() return clk_src == 2 and (bpm / clk_divs[ext_div]) or bpm end
local function swing_mult(s) return ((s == 0 and 1 or s) % 2 == 1) and (swing / 50) or ((100 - swing) / 50) end
local function route_idx(i) return flipped and (3 - i) or i end
local function step_to(cur, tgt, s) return (cur < tgt) and min(tgt, cur + s) or max(tgt, cur - s) end

local function draw_text(str, sx, sy)
  for c = 1, #str do
    local p = font[string.byte(str, c)]
    if p then
      for i = 1, 15 do
        if string.byte(p, i) == 49 then grid_led(sx + (c - 1) * 4 + ((i - 1) % 3), sy + flr((i - 1) / 3), 10) end
      end
    end
  end
end

local function chg_pg(pg)
  act_pg = pg
  pulse_h, corr_sel_h, pset_h = {}, {false, false}, nil
  corr_held_x, corr_target, corr_slewing = nil, nil, false
  if pg == 5 then midi_focus = 2 end
  redraw()
end

local function next_cell(t, src)
  local nb, nv = src.b, src.v
  if t.flip_z then
    nb = 0
  elseif t.pend_flip then
    nb = 1 - nb
    if nb == 1 then nv = rnd(0, 255) end
    t.pend_flip = false
  elseif t.lock == 2 then
    nb = 1 - nb
  elseif t.lock == 0 then
    if t.val_prob > 0 and rnd(1, 100) <= t.val_prob then nv = rnd(0, 255) end
    if t.bit_prob > 0 and rnd(1, 100) <= t.bit_prob then
      nb = 1 - nb
      if nb == 1 then nv = rnd(0, 255) end
    end
  end
  return {b = nb, v = nv}
end

local function shift_one(t, cell)
  for i = t.len, 2, -1 do t.reg[i] = t.reg[i - 1] end
  t.reg[1] = cell
end

local function has_and_trigs()
  for d = 1, 4 do for x = 1, 16 do if pulses[d].trigs[x] == 2 then return true end end end
  return false
end

local m, blk_m, blk_st = nil, nil, true
local pls_v, pls_d = 2, 1
local pls_m = metro.init(function()
  pls_v = pls_v + pls_d
  if pls_v >= 10 then pls_d = -1 elseif pls_v <= 2 then pls_d = 1 end
  if tracks[1].lock == 2 or tracks[2].lock == 2 or tracks[1].tie or tracks[2].tie or chained == 2 or (act_pg == 0 and has_and_trigs()) then redraw() end
end, 0.1)
pls_m:start()

local function seq_tick()
  step_ct = step_ct + 1
  local c_int = step_speed * swing_mult(step_ct)
  local t1, t2 = tracks[1], tracks[2]
  local sh = {false, false}

  if chained > 0 then
    t1.div_ct = t1.div_ct + 1
    if t1.div_ct >= TRK_DIVS[t1.div_idx] then
      t1.div_ct = 0
      local in1, in2 = next_cell(t1, t2.reg[t2.len]), next_cell(t2, t1.reg[t1.len])
      shift_one(t1, in1); shift_one(t2, in2)
      sh[1], sh[2] = true, true
    end
  else
    for k = 1, 2 do
      local t = tracks[k]
      t.div_ct = t.div_ct + 1
      if t.div_ct >= TRK_DIVS[t.div_idx] then
        t.div_ct = 0
        shift_one(t, next_cell(t, t.reg[t.len]))
        sh[k] = true
      end
    end
  end

  for i = 1, 2 do
    local di = route_idx(i)
    if sh[di] then
      local out, dk = tracks[i], tracks[di]
      local head = (chained == 2) and t1.reg[1] or dk.reg[1]
      local t_int = c_int * TRK_DIVS[(chained > 0) and t1.div_idx or dk.div_idx]
      if out.mode == 0 then
        if head.b == 1 and #dk.note_pool > 0 then
          kill_track(i)
          local off = dk.note_pool[flr((head.v / 256) * #dk.note_pool) + 1]
          local pv = (#dk.vel_pool > 0) and dk.vel_pool[rnd(1, #dk.vel_pool)] or glb_vel
          local pg = (#dk.gate_pool > 0) and dk.gate_pool[rnd(1, #dk.gate_pool)] or glb_gate
          out.act, out.act_ch = clamp(root_note + off, 0, 127), out.ch
          dk.act_g, dk.act_v, dk.act_o = pg, pv, flr(off / 12)
          tx(midi_note_on, out.act, pv, out.ch)
          if not dk.tie and pg < 100 then out.off_m:start(max(0.005, t_int * (pg / 100)), 1) end
        elseif not dk.tie then
          kill_track(i)
        end
      elseif (not dk.tie or head.b == 1) and #dk.cc_keys > 0 then
        local norm
        if #dk.cc_keys == 12 then
          norm, dk.act_cc_k = head.v / 255, flr((head.v / 256) * 12)
        else
          local deg = dk.cc_keys[flr((head.v / 256) * #dk.cc_keys) + 1]
          norm, dk.act_cc_k = deg / 11, deg
        end
        local lo = (#dk.vel_pool > 1) and dk.vel_pool[1] or 0
        local hi = (#dk.vel_pool > 0) and dk.vel_pool[#dk.vel_pool] or 127
        local tgt = clamp(flr(lo + norm * (hi - lo) + dk.cc_off + 0.5), 0, 127)
        local slw = (#dk.slew_pool > 0) and dk.slew_pool[rnd(1, #dk.slew_pool)] or 0
        dk.act_s = slw
        if slw == 0 then
          out.cc_cur, out.cc_tgt = tgt, nil
          if tgt ~= out.last_cc then out.last_cc = tgt; tx(midi_cc, out.mode, tgt, out.ch) end
        else
          if out.last_cc == nil then out.cc_cur, out.last_cc = tgt, tgt; tx(midi_cc, out.mode, tgt, out.ch) end
          out.cc_tgt = tgt
          out.cc_spd = abs(tgt - out.cc_cur) / max(0.01, t_int * (slw / 100))
        end
      end
    end
  end

  for g = 1, 2 do
    local si = route_idx(g)
    if sh[si] then
      kill_drum_grp(g)
      local any_d, src, lo = false, tracks[si], (g == 1) and 1 or 3
      for d = lo, lo + 1 do
        local p = pulses[d]
        local or_hits, or_sum, and_hits, and_sum, has_and, fire_and = 0, 0, 0, 0, false, true
        for x = 1, 16 do
          local st = p.trigs[x]
          if st == 1 and x <= src.len and src.reg[x].b == 1 then
            or_hits, or_sum = or_hits + 1, or_sum + src.reg[x].v
          elseif st == 2 then
            has_and = true
            if x > src.len or src.reg[x].b ~= 1 then fire_and = false
            else and_hits, and_sum = and_hits + 1, and_sum + src.reg[x].v end
          end
        end
        p.and_fired = (has_and and fire_and)
        if or_hits > 0 or p.and_fired then
          local tot_hits = or_hits + (p.and_fired and and_hits or 0)
          local tot_sum = or_sum + (p.and_fired and and_sum or 0)
          local base_v = 45 + flr(((tot_sum / tot_hits) / 255) * 64 + 0.5)
          local d_vel = (p.and_fired or or_hits >= 2) and min(127, base_v + 16) or base_v
          tx(midi_note_on, p.note, d_vel, p.ch)
          p.act, any_d = p.note, true
        end
      end
      if any_d and glb_gate < 100 then
        local d_int = c_int * TRK_DIVS[(chained > 0) and t1.div_idx or src.div_idx]
        drum_off_m[g]:start(max(0.005, d_int * (glb_gate / 100)), 1)
      end
    end
  end

  m.time = c_int
  if sh[1] or sh[2] then redraw() end
end

m = metro.init(seq_tick, step_speed)
blk_m = metro.init(function() blk_st = not blk_st; redraw() end, (60 / bpm) / 2)
for i = 1, 2 do
  tracks[i].off_m = metro.init(function() kill_track(i); redraw() end, 0.1, 1)
  drum_off_m[i] = metro.init(function() kill_drum_grp(i); redraw() end, 0.1, 1)
end
local midi_clk_m = metro.init(function() if clk_src == 1 and send_midi_clk then tx_sys(248) end end, (60 / bpm) / 24)
midi_clk_m:start()

local function upd_tempo()
  local b = 60 / eff_bpm()
  step_speed = b / 4
  m.time = step_speed * swing_mult(step_ct)
  blk_m.time, midi_clk_m.time = b / 2, (60 / bpm) / 24
  if clk_src == 1 and playing then m:start() else m:stop() end
end

local function soft_reset()
  kill_act()
  chained, flipped, root_note, step_ct, holds = 0, false, 60, 0, {}
  corrupt_sel, corr_sel_h, pulse_h = {true, true}, {false, false}, {}
  corr_held_x, corr_target, corr_slewing = nil, nil, false
  for i = 1, 2 do init_track_defaults(tracks[i], not playing) end
  init_pulses()
end

H_CFG[1] = {
  d = 2.0,
  hold = function()
    soft_reset()
    if clk_src == 1 and playing and send_midi_clk then tx_sys(252); tx_sys(250) end
    play_blink_t = sys_t
  end,
  tap = function()
    playing = not playing
    if playing then
      if clk_src == 1 then if send_midi_clk then tx_sys(250) end; m:start() end
    else
      if clk_src == 1 then if send_midi_clk then tx_sys(252) end; m:stop() end
      kill_act()
    end
  end
}
H_CFG[9] = {
  d = 0.6,
  hold = function() chained = (chained == 2) and 1 or 2 end,
  tap = function() chained = (chained == 0) and 1 or 0 end
}
H_CFG[16] = {
  d = 0.5,
  hold = function() save_buf(); buf_blink_t = sys_t end,
  tap = function() kill_act(); tracks[1].last_cc, tracks[2].last_cc = nil, nil; flipped = not flipped end
}
for i = 1, 2 do
  local t = tracks[i]
  H_CFG[i == 1 and 6 or 12] = {
    d = 0.5,
    hold = function() t.tie = not t.tie end,
    tap = function() t.div_idx, t.div_ct = (t.div_idx % 4) + 1, 0 end
  }
  H_CFG[i == 1 and 7 or 11] = {
    d = 0.25,
    hold = function() t.flip_z = true end,
    tap = function() t.pend_flip = true end,
    rel = function() t.flip_z = false end
  }
  H_CFG[i == 1 and 8 or 10] = {
    d = 0.6,
    hold = function() t.lock = (t.lock == 2) and 1 or 2 end,
    tap = function() t.lock = (t.lock == 0) and 1 or 0 end
  }
end

local gc_ct = 0
local sys_m = metro.init(function()
  sys_t = sys_t + 0.01
  gc_ct = gc_ct + 1
  if gc_ct >= 10 then gc_ct = 0; collectgarbage("step", 100) end

  for x, h in pairs(holds) do
    local c = H_CFG[x]
    if not h.mod and (sys_t - h.t) >= c.d then h.mod = true; c.hold(); redraw() end
  end
  for _, h in pairs(pulse_h) do
    if not h.mod and (sys_t - h.t) >= 0.6 then
      local p = pulses[h.d]
      p.trigs[h.x], h.mod = (p.trigs[h.x] == 2) and 1 or 2, true; redraw()
    end
  end
  if pset_h and not pset_h.mod and (sys_t - pset_h.t) >= 2.0 then
    pset_h.mod = true; save_pset(pset_h.n); redraw()
  end
  if play_blink_t > 0 and (sys_t - play_blink_t) >= 0.75 then play_blink_t = 0; redraw() end
  if buf_blink_t > 0 and (sys_t - buf_blink_t) >= 0.5 then buf_blink_t = 0; redraw() end
  if pset_blink_t > 0 and (sys_t - pset_blink_t) >= 0.75 then pset_blink_t, pset_blink_n = 0, nil; redraw() end
end, 0.01)

function event_midi(d1, d2, d3)
  if clk_src == 2 then
    if d1 == 248 then
      ext_beats = ext_beats + 1
      if ext_beats >= 24 then
        if last_beat_t > 0 and (sys_t - last_beat_t) > 0 then
          local eb = 60 / (sys_t - last_beat_t)
          if eb >= 20 and eb <= 300 then bpm = bpm * 0.8 + eb * 0.2; upd_tempo() end
        end
        last_beat_t, ext_beats = sys_t, 0
      elseif last_beat_t == 0 then last_beat_t = sys_t end
      if playing then
        ext_tick = ext_tick + 1
        if ext_tick >= 6 * clk_divs[ext_div] * swing_mult(step_ct) then ext_tick = 0; seq_tick() end
      end
    elseif d1 == 242 and d2 == 0 and d3 == 0 then recall_buf(); redraw()
    elseif d1 == 250 then recall_buf(); playing, last_beat_t, ext_beats = true, 0, 0; redraw()
    elseif d1 == 251 then playing, ext_tick, last_beat_t, ext_beats = true, 0, 0, 0; redraw()
    elseif d1 == 252 then playing = false; kill_act(); redraw() end
  end
  if d1 < 144 or d1 > 191 or midi_in == -1 or (midi_in > 0 and (d1 % 16) + 1 ~= midi_in) then return end
  if d1 <= 159 and d3 > 0 then
    root_note = clamp(d2, 0, 127)
  elseif d1 >= 176 then
    local gx = CC_MAP[d2]
    if gx then
      local on = d3 >= 64
      if on ~= (cc_st[d2] == true) then cc_st[d2] = on; event_grid(gx, 1, on and 1 or 0) end
    elseif (d2 == 112 or d2 == 113) and cc_st[d2] ~= d3 then
      cc_st[d2] = d3
      local t = tracks[d2 - 111]
      t.corrupt = (d3 / 127) * 100
      upd_prob(t); redraw()
    end
  end
end

local function inc_delta(y, big)
  return (y == 4 and 1) or (y == 5 and -1) or (y == 7 and big) or (y == 8 and -big)
end

local function toggle_pool_item(tbl, idx, def_idx, lo, hi)
  tbl[idx] = not tbl[idx]
  for i = lo, hi do if tbl[i] then return end end
  tbl[def_idx] = true
end

function event_grid(x, y, z)
  if z == 0 and y == 4 then
    if x == 1 or x == 16 then corr_sel_h[(x == 1) and 1 or 2] = false end
    if x == corr_held_x then
      if not corr_slewing and corr_target ~= nil then
        for i = 1, 2 do if corrupt_sel[i] then tracks[i].corrupt = corr_target; upd_prob(tracks[i]) end end
        redraw()
      end
      corr_held_x, corr_target, corr_slewing = nil, nil, false
      return
    end
  end

  if y == 1 then
    local p_m = {[3]=1, [4]=3, [14]=4, [15]=5}
    local c = H_CFG[x]
    if c then
      if z == 1 then
        holds[x] = {t = sys_t, mod = false}
      elseif holds[x] then
        local h = holds[x]
        holds[x] = nil
        if not h.mod then c.tap() end
        if c.rel then c.rel() end
      end
    elseif z == 1 then
      if x == 2 then
        recall_buf()
        if clk_src == 1 and playing and send_midi_clk then tx_sys(252); tx_sys(250) end
      elseif p_m[x] then chg_pg(act_pg == p_m[x] and 0 or p_m[x]); return end
    end
    redraw(); return
  end

  if act_pg == 1 and z == 1 then
    if y == 2 then
      if x == 1 then
        if #taps > 0 and (sys_t - taps[#taps]) > 2.0 then taps = {} end
        if #taps > 0 and (sys_t - taps[#taps]) < 0.1 then return end
        ins(taps, sys_t)
        if #taps > 1 then
          local d = (sys_t - taps[1]) / (#taps - 1)
          if d > 0 then bpm = flr(clamp(60 / d, 20, 300)); upd_tempo() end
        end
        if #taps > 4 then rem(taps, 1) end
      elseif x == 3 or x == 4 then clk_src = (x == 3) and 1 or 2; upd_tempo()
      elseif x == 16 and clk_src == 1 then send_midi_clk = not send_midi_clk
      elseif clk_src == 2 and x >= 12 and x <= 16 then ext_div = x - 11; upd_tempo() end
    elseif x == 13 and clk_src == 1 then
      local d = inc_delta(y, 10)
      if d then bpm = clamp(bpm + d, 20, 300); upd_tempo() end
    end
    redraw(); return
  elseif act_pg == 3 and z == 1 and x == 13 then
    local d = inc_delta(y, 5)
    if d then swing = clamp(swing + d, 25, 75); upd_tempo(); redraw() end
    return
  elseif act_pg == 4 and z == 1 then
    if x <= 7 or x >= 10 then
      local ti = (x <= 7) and 1 or 2
      local lx, t = (ti == 1) and x or (x - 9), tracks[ti]
      if y == 3 then
        toggle_pool_item(t.act_gates, lx, 4, 1, 7)
        t.gate_pool = rebuild_pool(t.act_gates, GATE_VALS)
        t.slew_pool = rebuild_pool(t.act_gates, CC_SLEW)
      elseif y == 4 then toggle_pool_item(t.act_vels, lx, 5, 1, 7); t.vel_pool = rebuild_pool(t.act_vels, VEL_VALS)
      elseif y == 5 then toggle_pool_item(t.act_octs, lx - 4, 0, -3, 3); rebuild_notes(t)
      elseif y == 7 or y == 8 then
        for i = 0, 11 do
          if MASK_UI[i][1] == lx and MASK_UI[i][2] == y then
            t.note_mask[i] = not t.note_mask[i]; rebuild_notes(t); break
          end
        end
      end
      redraw()
    end
    return
  elseif act_pg == 5 then
    if y == 2 and x >= 4 and x <= 11 then
      local n = x - 3
      if z == 1 then
        pset_h = {n = n, t = sys_t, mod = false}
      elseif pset_h and pset_h.n == n then
        if not pset_h.mod and pset_slot[n] then load_pset(n) end
        pset_h = nil; redraw()
      end
      return
    elseif z == 1 then
      if y == 2 and (x == 1 or x == 2) then midi_focus = x
      elseif midi_focus == 2 and (x == 15 or x == 16) and y >= 3 and y <= 8 then midi_sel_row, midi_sel_col = y, x
      elseif x == 13 then
        local d = inc_delta(y, 5)
        if d then
          if midi_focus == 1 then midi_in = clamp(midi_in + d, -1, 16)
          elseif midi_sel_row <= 4 then
            local ti = midi_sel_row - 2
            local t = tracks[ti]
            kill_track(ti)
            if midi_sel_col == 15 then t.mode, t.last_cc = clamp(t.mode + d, 0, 127), nil
            else t.ch = clamp(t.ch + d, -1, 16) end
          else
            local p = pulses[midi_sel_row - 4]
            if p.act then tx(midi_note_off, p.act, 0, p.ch); p.act = nil end
            if midi_sel_col == 15 then p.note = clamp(p.note + d, 0, 127)
            else p.ch = clamp(p.ch + d, -1, 16) end
          end
        end
      end
      redraw()
    end
    return
  end

  if act_pg == 0 then
    if (y == 2 or y == 3) and z == 1 then tracks[y - 1].len = x; redraw()
    elseif y == 4 and z == 1 then
      if x == 1 or x == 16 then
        local idx, other = (x == 1) and 1 or 2, (x == 1) and 2 or 1
        corr_sel_h[idx] = true
        if corr_sel_h[other] then corrupt_sel[1], corrupt_sel[2] = true, true
        else corrupt_sel[idx], corrupt_sel[other] = true, false end
        redraw()
      elseif x >= 3 and x <= 14 then
        corr_held_x, corr_target, corr_press_t, corr_slewing = x, ((x - 3) / 11) * 100, sys_t, false
      end
    elseif y >= 5 and y <= 8 then
      local d, k = y - 4, y * 100 + x
      if z == 1 then pulse_h[k] = {d = d, x = x, t = sys_t, mod = false}
      elseif pulse_h[k] then
        if not pulse_h[k].mod then pulses[d].trigs[x] = (pulses[d].trigs[x] == 0) and 1 or 0 end
        pulse_h[k] = nil; redraw()
      end
    end
  end
end

local function draw_inc(c) grid_led(c, 4, 12); grid_led(c, 5, 6); grid_led(c, 7, 12); grid_led(c, 8, 6) end
local function lock_br(l) return l == 0 and 4 or (l == 1 and 15 or pls_v) end
local function flip_br(t, x) return t.flip_z and 2 or ((holds[x] or t.pend_flip) and 15 or 4) end
local function div_br(t)
  local peak = DIV_BR[t.div_idx]
  return t.tie and max(1, flr(peak * ((pls_v - 2) / 8) + 0.5)) or peak
end

local function hw_redraw()
  grid_led_all(0)
  local t1, t2 = tracks[1], tracks[2]

  grid_led(1, 1, (play_blink_t > 0 and (sys_t - play_blink_t) < 0.75) and (blk_st and 15 or 0) or (playing and 15 or 4))
  grid_led(2, 1, 4)
  for _, b in ipairs(p_btns) do
    local is_c = (b[2] == 1)
    grid_led(b[1], 1, act_pg == b[2] and (is_c and (blk_st and 15 or 6) or 15) or (is_c and (blk_st and 8 or 2) or 4))
  end

  grid_led(6, 1, div_br(t1))
  grid_led(7, 1, flip_br(t1, 7))
  grid_led(8, 1, lock_br(t1.lock))
  grid_led(9, 1, chained == 0 and 2 or (chained == 1 and 15 or pls_v))
  grid_led(10, 1, lock_br(t2.lock))
  grid_led(11, 1, flip_br(t2, 11))
  grid_led(12, 1, div_br(t2))
  grid_led(16, 1, (buf_blink_t > 0 and (sys_t - buf_blink_t) < 0.5) and (blk_st and 15 or 0) or (flipped and 15 or 4))

  if act_pg == 1 then
    grid_led(1, 2, blk_st and 15 or 4)
    grid_led(3, 2, clk_src == 1 and 15 or 4)
    grid_led(4, 2, clk_src == 2 and 15 or 4)
    if clk_src == 2 then
      draw_text("EXT", 1, 4)
      for i = 1, #clk_divs do grid_led(i + 11, 2, ext_div == i and 15 or 4) end
    else
      draw_text(tostring(flr(bpm + 0.5)), 1, 4)
      draw_inc(13); grid_led(16, 2, send_midi_clk and 15 or 1)
    end
  elseif act_pg == 3 then
    draw_inc(13); draw_text(tostring(swing) .. "%", 1, 4)
  elseif act_pg == 4 then
    for ti = 1, 2 do
      local t, out, xo = tracks[ti], tracks[route_idx(ti)], (ti == 1) and 0 or 9
      local is_cc = (out.mode > 0)
      local cg, cs = (not is_cc and out.act) and t.act_g or nil, (is_cc and playing) and t.act_s or nil
      local cv, co = (not is_cc and out.act) and t.act_v or nil, (not is_cc and out.act) and t.act_o or nil
      for i = 1, 7 do
        local g_hit = (not is_cc and cg == GATE_VALS[i]) or (is_cc and cs == CC_SLEW[i])
        grid_led(xo + i, 3, g_hit and 15 or (t.act_gates[i] and 8 or (i == 4 and 4 or 2)))
        grid_led(xo + i, 4, cv == VEL_VALS[i] and 15 or (t.act_vels[i] and 8 or (i == 5 and 4 or 2)))
        grid_led(xo + i, 5, co == (i - 4) and 15 or (t.act_octs[i - 4] and 8 or (i == 4 and 4 or 2)))
      end
      local cd = is_cc and (playing and t.act_cc_k or nil) or (out.act and ((out.act - root_note) % 12) or nil)
      for i = 0, 11 do
        local p = MASK_UI[i]
        grid_led(p[1] + xo, p[2], cd == i and 15 or (t.note_mask[i] and 8 or 2))
      end
    end
  elseif act_pg == 5 then
    grid_led(1, 2, midi_focus == 1 and 15 or 4)
    grid_led(2, 2, midi_focus == 2 and 15 or 4)
    for n = 1, 8 do
      local br = (pset_blink_n == n) and (blk_st and 15 or 0) or (act_pset == n and 15 or (pset_slot[n] and 10 or 2))
      grid_led(n + 3, 2, br)
    end
    draw_inc(13)
    if midi_focus == 1 then
      draw_text(ch_strs[midi_in], 1, 4)
    else
      for ry = 3, 8 do
        grid_led(15, ry, (midi_sel_row == ry and midi_sel_col == 15) and 15 or 4)
        grid_led(16, ry, (midi_sel_row == ry and midi_sel_col == 16) and 15 or 4)
      end
      if midi_sel_row <= 4 then
        local t = tracks[midi_sel_row - 2]
        draw_text(midi_sel_col == 15 and (t.mode == 0 and "SEQ" or tostring(t.mode)) or ch_strs[t.ch], 1, 4)
      else
        local p = pulses[midi_sel_row - 4]
        draw_text(midi_sel_col == 15 and tostring(p.note) or ch_strs[p.ch], 1, 4)
      end
    end
  else
    for k = 1, 2 do
      local t, ry, pri = tracks[k], k + 1, (k == route_idx(1))
      local h1, h0, b1, b0 = pri and 15 or 10, pri and 6 or 3, pri and 11 or 6, pri and 3 or 1
      for x = 1, 16 do
        grid_led(x, ry, x == 1 and (t.reg[1].b == 1 and h1 or h0) or (x <= t.len and (t.reg[x].b == 1 and b1 or b0) or 0))
      end
    end

    grid_led(1, 4, corrupt_sel[1] and 15 or 3)
    grid_led(16, 4, corrupt_sel[2] and 15 or 3)
    local norm = (corrupt_sel[1] and t1 or t2).corrupt / 100
    local scaled, bar_br = norm * 11, norm * 15
    for x = 3, 14 do
      local br = flr(clamp(scaled - (x - 3) + 1, 0, 1) * bar_br + 0.5)
      grid_led(x, 4, br == 0 and 1 or br)
    end

    for d = 1, 4 do
      local p, ry, src = pulses[d], d + 4, tracks[route_idx((d <= 2) and 1 or 2)]
      for x = 1, 16 do
        local st = p.trigs[x]
        grid_led(x, ry, st == 1 and ((x <= src.len and src.reg[x].b == 1) and 15 or 8) or (st == 2 and (p.and_fired and 15 or pls_v) or 0))
      end
    end
  end
  grid_refresh()
end

sys_m:start()
blk_m:start()
upd_tempo()
local rndr_m = metro.init(function()
  local dt = 1 / 30
  if corr_held_x ~= nil and corr_target ~= nil then
    if not corr_slewing and (sys_t - corr_press_t) >= 0.2 then corr_slewing = true end
    if corr_slewing then
      local step, done = 80 * dt, true
      for i = 1, 2 do
        if corrupt_sel[i] then
          local t = tracks[i]
          t.corrupt = step_to(t.corrupt, corr_target, step)
          upd_prob(t)
          if t.corrupt ~= corr_target then done = false end
        end
      end
      grid_dirty = true
      if done then corr_target = nil end
    end
  end
  for i = 1, 2 do
    local t = tracks[i]
    if t.mode > 0 and t.cc_tgt ~= nil then
      t.cc_cur = step_to(t.cc_cur, t.cc_tgt, t.cc_spd * dt)
      local cv = flr(t.cc_cur + 0.5)
      if cv ~= t.last_cc then t.last_cc = cv; tx(midi_cc, t.mode, cv, t.ch) end
      if t.cc_cur == t.cc_tgt then t.cc_tgt = nil end
    end
  end
  if grid_dirty then hw_redraw(); grid_dirty = false end
end, 1 / 30)
rndr_m:start()