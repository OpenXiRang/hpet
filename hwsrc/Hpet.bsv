package Hpet;

import Vector::*;
import ConfigReg::*;
import RegIf::*;
import HpetRegs::*;

typedef struct {
  Bool legacyRoute;
} HpetCfg;

interface HpetIfc#(numeric type aw, numeric type dw, numeric type timers);
  interface RegIf#(aw, dw) regs;
  (* always_ready *) method Bool irq;
endinterface

module mkHpet#(HpetCfg cfg)(HpetIfc#(aw, dw, timers))
    provisos (Mul#(TDiv#(dw, 8), 8, dw), Add#(_a, 9, aw),
              Add#(_w0, 1, dw), Add#(_w1, 32, dw),
              Add#(_i0, TLog#(TAdd#(timers, 1)), 9));

  HpetRegsIfc#(aw, dw, timers) r <- mkHpetRegs;

  Integer nTmr = valueOf(timers);
  Reg#(Bit#(64)) mainCnt[2] <- mkCReg(2, 0);
  Vector#(timers, Array#(Reg#(Bit#(32)))) cmpDyn  <- replicateM(mkCReg(2, 0));
  Vector#(timers, Array#(Reg#(Bit#(32)))) periodR <- replicateM(mkCReg(2, 0));
  Vector#(timers, Array#(Reg#(Bool)))     useDynR <- replicateM(mkCReg(2, False));

  (* no_implicit_conditions, fire_when_enabled *)
  rule drive_regs;
    Bit#(5) numTimCap = fromInteger(nTmr - 1);
    Bit#(16) nt16 = fromInteger(nTmr);
    Bit#(32) gcap0 = { 16'h8086, pack(cfg.legacyRoute), 1'b0, 1'b1, numTimCap, 8'h01 };
    r.arch_id_in(32'h0600_0056 | zeroExtend(r.gen_conf_leg_rt & 0));
    r.cap_in({ 15'b0, pack(cfg.legacyRoute), nt16 });
    r.version_in(32'h0001_0000);
    r.gcap_lo_in(gcap0);
    r.gcap_hi_in(32'd10000000);
    r.main_cnt_lo_in(mainCnt[0][31:0]);
    r.main_cnt_hi_in(mainCnt[0][63:32]);
  endrule

  rule step_timer;
    if (r.gen_conf_enable == 1'b1) begin
      Bit#(64) nxt = mainCnt[0] + 1;
      mainCnt[0] <= nxt;
      Bit#(32) setMask = 0;
      for (Integer i = 0; i < nTmr; i = i + 1) begin
        Bit#(32) cfgI = r.tn_conf[i];
        Bit#(32) curCmp = useDynR[i][0] ? cmpDyn[i][0] : r.tn_comp[i];
        if (nxt[31:0] == curCmp) begin
          if (cfgI[2] == 1'b1) setMask = setMask | (32'h1 << i);
          if (cfgI[3] == 1'b1) begin
            cmpDyn[i][0]  <= curCmp + periodR[i][0];
            useDynR[i][0] <= True;
          end
        end
      end
      if (setMask != 0) r.gintr_sta_set(setMask);
    end
  endrule

  interface RegIf regs;
    method ActionValue#(RegRsp#(dw)) access(RegReq#(aw, dw) req);
      Bit#(9) a = truncate(req.addr);
      if (req.write) begin
        Bit#(32) v = truncate(req.wdata);
        if (a == 9'h0F0) begin
          mainCnt[1] <= { mainCnt[1][63:32], v };
        end else if (a == 9'h0F4) begin
          mainCnt[1] <= { v, mainCnt[1][31:0] };
        end else if (a >= 9'h100 && a < 9'h100 + fromInteger(nTmr * 32)) begin
          Bit#(9) rel = a - 9'h100;
          Bit#(9) idx9 = rel >> 5;
          Bit#(5) sub = rel[4:0];
          for (Integer i = 0; i < nTmr; i = i + 1) begin
            if (idx9 == fromInteger(i)) begin
              if (sub == 5'h00 && v[3] == 1'b0) begin
                useDynR[i][1] <= False;
              end else if (sub == 5'h08) begin
                if (r.tn_conf[i][3] == 1'b1) begin
                  if (r.tn_conf[i][6] == 1'b1) begin
                    cmpDyn[i][1]  <= v;
                    useDynR[i][1] <= False;
                  end else begin
                    periodR[i][1] <= v;
                    cmpDyn[i][1]  <= mainCnt[1][31:0] + v;
                    useDynR[i][1] <= True;
                  end
                end else begin
                  cmpDyn[i][1]  <= v;
                  useDynR[i][1] <= False;
                end
              end
            end
          end
        end
      end
      let rsp <- r.regs.access(req);
      return rsp;
    endmethod
  endinterface

  method Bool irq = (r.gintr_sta != 0);
endmodule

endpackage
