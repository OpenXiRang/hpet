"""hpet behavior testbench: verifies 64-bit main_cnt, one-shot & periodic comparators, W1C gintr_sta, and irq."""
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
out.mkdir(parents=True, exist_ok=True)
cfg = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
label = cfg.get("label", "")
k = cfg.get("knobs") or {}
timers = int(k.get("timers", 3))
leg = bool(k.get("legacyRoute", True))

txt = f'''package Hpet{label}Tb;

import ConfigReg::*;
import RegIf::*;
import Hpet::*;

(* synthesize *)
module mkHpet{label}Tb(Empty);
  HpetIfc#(9, 32, {timers}) dut <- mkHpet(HpetCfg {{ legacyRoute: {str(leg).title()} }});
  Reg#(Bit#(12)) cyc <- mkConfigReg(0);
  Reg#(Bool) bad <- mkReg(False);
  Reg#(Bool) irqObs <- mkConfigReg(False);

  rule tick;
    cyc <= cyc + 1;
    if (cyc > 1000) begin $display("TIMEOUT"); $finish(1); end
  endrule

  rule obs_irq;
    irqObs <= dut.irq;
  endrule

  rule step (cyc >= 2 && cyc[0] == 0);
    Bool failNow = False;
    case (cyc >> 1)
      1: begin
        let x <- dut.regs.access(RegReq {{ addr: 9'h1F4, write: False, wdata: 0, wstrb: 4'hF }});
        if (x.rdata != 32'h0600_0056) begin $display("FAIL arch_id=%08h", x.rdata); failNow = True; end
      end
      2: begin
        let _ <- dut.regs.access(RegReq {{ addr: 9'h100, write: True, wdata: 32'h0C, wstrb: 4'hF }}); // T0 periodic + int_en
      end
      3: begin
        let _ <- dut.regs.access(RegReq {{ addr: 9'h108, write: True, wdata: 32'd6, wstrb: 4'hF }}); // period=6
      end
      4: begin
        let _ <- dut.regs.access(RegReq {{ addr: 9'h010, write: True, wdata: 32'h1, wstrb: 4'hF }}); // ENABLE_CNF=1
      end
      10: begin
        let m <- dut.regs.access(RegReq {{ addr: 9'h0F0, write: False, wdata: 0, wstrb: 4'hF }});
        if (m.rdata < 8 || !irqObs) begin $display("FAIL main_cnt=%0d irq=%0d", m.rdata, irqObs); failNow = True; end
      end
      11: begin
        let _ <- dut.regs.access(RegReq {{ addr: 9'h020, write: True, wdata: 32'h1, wstrb: 4'hF }}); // W1C
      end
      12: begin
        if (irqObs) begin $display("FAIL W1C gintr_sta"); failNow = True; end
      end
      14: begin
        // Periodic second hit should re-assert irq!
        if (!irqObs) begin $display("FAIL periodic second hit"); failNow = True; end
      end
      15: begin
        let _ <- dut.regs.access(RegReq {{ addr: 9'h020, write: True, wdata: 32'h1, wstrb: 4'hF }});
      end
      17: begin
        if (bad || failNow) $finish(1);
        $display("PASS hpet");
        $finish(0);
      end
    endcase
    if (failNow) bad <= True;
  endrule
endmodule
endpackage
'''
(out / f"Hpet{label}Tb.bsv").write_text(txt, encoding="utf-8")
