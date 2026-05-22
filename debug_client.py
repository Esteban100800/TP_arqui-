"""
Cliente para la Debug Unit del procesador RISC-V.
Se comunica con la FPGA via UART usando el protocolo definido en debug_unit.v

Protocolo:
  CMD_HALT   0x01  →  ACK
  CMD_RUN    0x02  →  ACK
  CMD_STEP   0x03  →  ACK
  CMD_LOAD   0x04  addr(4B) instr(4B)  →  ACK
  CMD_RD_REG 0x05  reg(1B)             →  data(4B)
  CMD_RD_MEM 0x06  addr(4B)            →  data(4B)
  CMD_WR_MEM 0x07  addr(4B) data(4B)  →  ACK
  CMD_RESET  0x08  →  ACK  (resetea PC=0, mantiene halt)

Todos los campos de más de 1 byte van MSB primero.
ACK = 0xAA
"""

import struct
import serial

CMD_HALT   = 0x01
CMD_RUN    = 0x02
CMD_STEP   = 0x03
CMD_LOAD   = 0x04
CMD_RD_REG = 0x05
CMD_RD_MEM = 0x06
CMD_WR_MEM = 0x07
CMD_RESET  = 0x08
CMD_RD_IFID  = 0x09   # → 12 bytes (PC, PC+4, INSTR)
CMD_RD_IDEX  = 0x0A   # → 20 bytes (PC, RS1, RS2, IMM, CTRL)
CMD_RD_EXMEM = 0x0B   # → 20 bytes (PC+4, ALU, RS2, BTGT, CTRL)
CMD_RD_MEMWB = 0x0C   # → 16 bytes (PC+4, ALU, MDATA, CTRL)
ACK        = 0xAA


class DebugClient:
    def __init__(self, port, baud=9600, timeout=2):
        self.ser = serial.Serial(port, baud, timeout=timeout)
        print(f"Conectado a {port} @ {baud} baud")

    def close(self):
        self.ser.close()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    # ----------------------------------------------------------------
    # Primitivas de comunicación
    # ----------------------------------------------------------------
    def _send(self, data: bytes):
        self.ser.write(data)

    def _recv(self, n: int) -> bytes:
        data = self.ser.read(n)
        if len(data) != n:
            raise TimeoutError(f"Esperaba {n} bytes, recibí {len(data)}")
        return data

    def _ack(self):
        resp = self._recv(1)[0]
        if resp != ACK:
            raise RuntimeError(f"Respuesta inesperada: 0x{resp:02X} (esperaba ACK 0xAA)")

    def _u32_be(self, value: int) -> bytes:
        return struct.pack(">I", value & 0xFFFFFFFF)

    def _recv_u32(self) -> int:
        return struct.unpack(">I", self._recv(4))[0]

    # ----------------------------------------------------------------
    # Comandos
    # ----------------------------------------------------------------
    def halt(self):
        """Congela el pipeline."""
        self._send(bytes([CMD_HALT]))
        self._ack()

    def run(self):
        """Libera el pipeline para que ejecute libremente."""
        self._send(bytes([CMD_RUN]))
        self._ack()

    def step(self):
        """Ejecuta exactamente un ciclo de reloj (requiere halt previo)."""
        self._send(bytes([CMD_STEP]))
        self._ack()

    def reset_cpu(self):
        """Resetea el procesador (PC=0), mantiene halt activo. No borra BRAM."""
        self._send(bytes([CMD_RESET]))
        self._ack()

    def load_instruction(self, addr: int, instr: int):
        """
        Escribe una instrucción de 32 bits en la memoria de instrucciones.
        addr: dirección en bytes (múltiplo de 4)
        instr: palabra de 32 bits
        """
        self._send(bytes([CMD_LOAD]) + self._u32_be(addr) + self._u32_be(instr))
        self._ack()

    def read_reg(self, reg: int) -> int:
        """Lee el valor de x0-x31."""
        if not 0 <= reg <= 31:
            raise ValueError(f"Registro inválido: {reg}")
        self._send(bytes([CMD_RD_REG, reg]))
        return self._recv_u32()

    def read_mem(self, addr: int) -> int:
        """Lee una palabra de 32 bits de la memoria de datos."""
        self._send(bytes([CMD_RD_MEM]) + self._u32_be(addr))
        return self._recv_u32()

    def write_mem(self, addr: int, data: int):
        """Escribe una palabra de 32 bits en la memoria de datos."""
        self._send(bytes([CMD_WR_MEM]) + self._u32_be(addr) + self._u32_be(data))
        self._ack()

    # ----------------------------------------------------------------
    # Operaciones de alto nivel
    # ----------------------------------------------------------------
    def load_program(self, instructions: list, base_addr: int = 0):
        """
        Carga una lista de instrucciones (int de 32 bits) en la imem.
        Hace halt antes de cargar y deja el procesador en halt al terminar.
        """
        self.halt()
        self.reset_cpu()   # PC=0, pipeline flush, listo para ejecutar desde 0
        print(f"Cargando {len(instructions)} instrucciones desde 0x{base_addr:08X}...")
        for i, instr in enumerate(instructions):
            addr = base_addr + i * 4
            self.load_instruction(addr, instr)
            print(f"  [{i:3d}] 0x{addr:08X} <- 0x{instr:08X}")
        print("Carga completa.")

    def dump_regs(self):
        """Imprime el estado de todos los registros x0-x31."""
        print("─" * 48)
        print("  Banco de registros")
        print("─" * 48)
        for i in range(32):
            val = self.read_reg(i)
            signed = val if val < 0x80000000 else val - 0x100000000
            print(f"  x{i:<2d} = 0x{val:08X}  ({signed:d})")
        print("─" * 48)

    def dump_mem(self, base_addr: int, words: int):
        """Vuelca 'words' palabras de memoria de datos desde base_addr."""
        print("─" * 48)
        print(f"  Memoria de datos [0x{base_addr:08X} .. 0x{base_addr + words*4 - 4:08X}]")
        print("─" * 48)
        for i in range(words):
            addr = base_addr + i * 4
            val  = self.read_mem(addr)
            print(f"  0x{addr:08X}: 0x{val:08X}  ({val:d})")
        print("─" * 48)

    def run_steps(self, n: int):
        """Avanza exactamente n ciclos de reloj."""
        for _ in range(n):
            self.step()
        print(f"Ejecutados {n} ciclos.")

    # ----------------------------------------------------------------
    # Lectura de latches de pipeline
    # ----------------------------------------------------------------
    def read_ifid(self) -> dict:
        """Lee latch IF/ID: 3 palabras (PC, PC+4, INSTR)."""
        self._send(bytes([CMD_RD_IFID]))
        return {
            "pc":    self._recv_u32(),
            "pc4":   self._recv_u32(),
            "instr": self._recv_u32(),
        }

    def read_idex(self) -> dict:
        """Lee latch ID/EX: 5 palabras (PC, RS1, RS2, IMM, CTRL).
        CTRL[31:27]=rd [26:22]=rs1a [21:17]=rs2a [16:13]=alu_op
             [12]=alu_src [11]=mem_rd [10]=mem_wr [9]=reg_wr
             [8]=mem2reg [7]=branch [6]=jump
        """
        self._send(bytes([CMD_RD_IDEX]))
        pc   = self._recv_u32()
        rs1  = self._recv_u32()
        rs2  = self._recv_u32()
        imm  = self._recv_u32()
        ctrl = self._recv_u32()
        return {
            "pc":       pc,
            "rs1_data": rs1,
            "rs2_data": rs2,
            "imm":      imm,
            "rd":       (ctrl >> 27) & 0x1F,
            "rs1_addr": (ctrl >> 22) & 0x1F,
            "rs2_addr": (ctrl >> 17) & 0x1F,
            "alu_op":   (ctrl >> 13) & 0x0F,
            "alu_src":  (ctrl >> 12) & 0x01,
            "mem_read": (ctrl >> 11) & 0x01,
            "mem_write":(ctrl >> 10) & 0x01,
            "reg_write":(ctrl >>  9) & 0x01,
            "mem2reg":  (ctrl >>  8) & 0x01,
            "branch":   (ctrl >>  7) & 0x01,
            "jump":     (ctrl >>  6) & 0x01,
        }

    def read_exmem(self) -> dict:
        """Lee latch EX/MEM: 5 palabras (PC+4, ALU, RS2, BTGT, CTRL).
        CTRL[31:27]=rd [26]=mem_rd [25]=mem_wr [24]=reg_wr
             [23]=mem2reg [22]=branch_taken
        """
        self._send(bytes([CMD_RD_EXMEM]))
        pc4  = self._recv_u32()
        alu  = self._recv_u32()
        rs2  = self._recv_u32()
        btgt = self._recv_u32()
        ctrl = self._recv_u32()
        return {
            "pc4":          pc4,
            "alu_result":   alu,
            "rs2_data":     rs2,
            "branch_target":btgt,
            "rd":           (ctrl >> 27) & 0x1F,
            "mem_read":     (ctrl >> 26) & 0x01,
            "mem_write":    (ctrl >> 25) & 0x01,
            "reg_write":    (ctrl >> 24) & 0x01,
            "mem2reg":      (ctrl >> 23) & 0x01,
            "branch_taken": (ctrl >> 22) & 0x01,
        }

    def read_memwb(self) -> dict:
        """Lee latch MEM/WB: 4 palabras (PC+4, ALU, MDATA, CTRL).
        CTRL[31:27]=rd [26]=reg_wr [25]=mem2reg
        """
        self._send(bytes([CMD_RD_MEMWB]))
        pc4  = self._recv_u32()
        alu  = self._recv_u32()
        mdat = self._recv_u32()
        ctrl = self._recv_u32()
        return {
            "pc4":        pc4,
            "alu_result": alu,
            "mem_data":   mdat,
            "rd":         (ctrl >> 27) & 0x1F,
            "reg_write":  (ctrl >> 26) & 0x01,
            "mem2reg":    (ctrl >> 25) & 0x01,
        }

    def dump_latches(self):
        """Imprime el contenido de los 4 latches de pipeline."""
        from riscv_instr import decode

        sep = "─" * 56

        l_ifid = self.read_ifid()
        print(sep)
        print("  Latch IF/ID")
        print(sep)
        print(f"  PC       = 0x{l_ifid['pc']:08X}")
        print(f"  PC+4     = 0x{l_ifid['pc4']:08X}")
        print(f"  INSTR    = 0x{l_ifid['instr']:08X}  {decode(l_ifid['instr'], l_ifid['pc'])}")

        l_idex = self.read_idex()
        imm_s = l_idex['imm'] if l_idex['imm'] < 0x80000000 else l_idex['imm'] - 0x100000000
        print(sep)
        print("  Latch ID/EX")
        print(sep)
        print(f"  PC       = 0x{l_idex['pc']:08X}")
        print(f"  rs1      = 0x{l_idex['rs1_data']:08X}  (x{l_idex['rs1_addr']})")
        print(f"  rs2      = 0x{l_idex['rs2_data']:08X}  (x{l_idex['rs2_addr']})")
        print(f"  imm      = 0x{l_idex['imm']:08X}  ({imm_s:+d})")
        print(f"  rd       = x{l_idex['rd']}")
        print(f"  ctrl     = ALU_OP={l_idex['alu_op']:04b} SRC={l_idex['alu_src']} "
              f"MR={l_idex['mem_read']} MW={l_idex['mem_write']} RW={l_idex['reg_write']} "
              f"M2R={l_idex['mem2reg']} BR={l_idex['branch']} JMP={l_idex['jump']}")

        # --- Nuevo diagnóstico: extraer imm desde IF/ID.instr y comparar ---
        instr = l_ifid['instr']
        def sign_extend(val, bits):
            sign_bit = 1 << (bits - 1)
            return val - (1 << bits) if (val & sign_bit) else val

        opcode = instr & 0x7F
        imm_ifid = 0
        # J-type (JAL)
        if opcode == 0x6F:
            imm = ((instr >> 31) & 0x1) << 20
            imm |= ((instr >> 21) & 0x3FF) << 1
            imm |= ((instr >> 20) & 0x1) << 11
            imm |= ((instr >> 12) & 0xFF) << 12
            imm_ifid = sign_extend(imm, 21)
        # B-type (branches)
        elif opcode == 0x63:
            imm = ((instr >> 31) & 0x1) << 12
            imm |= ((instr >> 7) & 0x1) << 11
            imm |= ((instr >> 25) & 0x3F) << 5
            imm |= ((instr >> 8) & 0xF) << 1
            imm_ifid = sign_extend(imm, 13)
        # I-type (e.g. JALR, immediates)
        elif opcode in (0x13, 0x03, 0x67, 0x73):
            imm = (instr >> 20) & 0xFFF
            imm_ifid = sign_extend(imm, 12)
        else:
            imm_ifid = 0

        imm_idex_signed = l_idex['imm'] if l_idex['imm'] < 0x80000000 else l_idex['imm'] - 0x100000000
        print(f"    [diag] imm_from_IF/ID(instr) = 0x{(imm_ifid & 0xFFFFFFFF):08X}  ({imm_ifid:+d})")
        if imm_ifid != imm_idex_signed:
            print("    >>> WARNING: ID/EX.imm != immediate decoded from IF/ID.instr (ID stage may not have extracted imm)")

        # candidatos de target usando imm extraído de la instrucción (IF/ID) y el PC de IF/ID o ID/EX
        cand_ifid = (l_ifid['pc'] + imm_ifid) & 0xFFFFFFFF
        cand_idex_pc = (l_idex['pc'] + imm_idex_signed) & 0xFFFFFFFF
        cand_idex_pc4 = (l_idex['pc'] + 4 + imm_idex_signed) & 0xFFFFFFFF

        # continuar con lectura de EX/MEM y comprobaciones previas
        l_exmem = self.read_exmem()
        print(sep)
        print("  Latch EX/MEM")
        print(sep)
        print(f"  PC+4          = 0x{l_exmem['pc4']:08X}")
        print(f"  ALU result    = 0x{l_exmem['alu_result']:08X}  ({l_exmem['alu_result']:d})")
        print(f"  rs2_data      = 0x{l_exmem['rs2_data']:08X}")
        print(f"  branch_target = 0x{l_exmem['branch_target']:08X}")

        # comparar con candidatos y mostrar coincidencias
        matches = []
        if l_exmem['branch_target'] == cand_idex_pc:
            matches.append("ID/EX.pc + ID/EX.imm")
        if l_exmem['branch_target'] == cand_idex_pc4:
            matches.append("ID/EX.(pc+4) + ID/EX.imm")
        if l_exmem['branch_target'] == cand_ifid:
            matches.append("IF/ID.pc + imm_from_instr")

        print(f"    (candidates: ID/EX.pc+imm=0x{cand_idex_pc:08X}, ID/EX.pc+4+imm=0x{cand_idex_pc4:08X}, IF/ID.pc+imm=0x{cand_ifid:08X})")
        if matches:
            print(f"    >>> MATCH: EX branch_target == {', '.join(matches)}")
        else:
            print("    >>> NO MATCH: EX branch_target doesn't equal any candidate (possible other bug).")

        if l_exmem['branch_target'] != cand_idex_pc:
            print("    >>> WARNING: branch target differs from ID/EX.pc+imm (posible uso de PC+4 en lugar de PC, o imm perdido en ID)")

        print(f"  rd            = x{l_exmem['rd']}")
        print(f"  ctrl          = MR={l_exmem['mem_read']} MW={l_exmem['mem_write']} "
              f"RW={l_exmem['reg_write']} M2R={l_exmem['mem2reg']} BR_TAKEN={l_exmem['branch_taken']}")

        l_memwb = self.read_memwb()
        print(sep)
        print("  Latch MEM/WB")
        print(sep)
        print(f"  PC+4       = 0x{l_memwb['pc4']:08X}")
        print(f"  ALU result = 0x{l_memwb['alu_result']:08X}")
        print(f"  MEM data   = 0x{l_memwb['mem_data']:08X}")
        print(f"  rd         = x{l_memwb['rd']}")
        print(f"  ctrl       = RW={l_memwb['reg_write']} M2R={l_memwb['mem2reg']}")
        print(sep)

    def dump_all(self, dmem_words: int = 16):
        """Vuelca registros, latches y memoria de datos en un solo bloque."""
        self.dump_regs()
        self.dump_latches()
        self.dump_mem(base_addr=0, words=dmem_words)


# ----------------------------------------------------------------
# Ejemplo de uso
# ----------------------------------------------------------------
if __name__ == "__main__":
    import sys
    from riscv_instr import ADDI, ADD, SW, BNE, NOP, HALT, disasm

    # Programa: suma 0+1+2+...+(N-1) en x10, guarda en mem[0]
    # x5=i  x6=N  x10=acumulador
    # 0x00  ADDI x5,  x0, 0
    # 0x04  ADDI x6,  x0, N
    # 0x08  ADDI x10, x0, 0
    # 0x0C  ADD  x10, x10, x5   <- loop
    # 0x10  ADDI x5,  x5,  1
    # 0x14  BNE  x5,  x6,  -8
    # 0x18  SW   x0,  x10, 0    mem[0] = acum
    N = 5              # iteraciones: suma 0+1+...+(N-1) = N*(N-1)/2 = 10
    BRANCH_PENALTY = 2 # BNE resuelto en EX/MEM → flush de IF/ID e ID/EX (2 burbujas)
    PIPELINE_DEPTH = 5

    # x5=i  x6=límite  x10=acumulador  →  mem[0] = N*(N-1)/2
    program = [
        ADDI(5,  0,  0),    # 0x00  i = 0
        ADDI(6,  0,  N),    # 0x04  límite = N
        ADDI(10, 0,  0),    # 0x08  acc = 0
        ADD (10, 10, 5),    # 0x0C  acc += i          ← inicio del loop
        ADDI(5,  5,  1),    # 0x10  i++
        BNE (5,  6, -8),    # 0x14  si i != N → 0x0C
        SW  (0,  10, 0),    # 0x18  mem[0] = acc
        NOP(),              # 0x1C
        NOP(),              # 0x20
        NOP(),              # 0x24
        HALT(),             # 0x28  bucle infinito — evita fetch de basura
    ]

    # 3 init + (N-1) iters tomadas×(3+penalidad) + 1 iter no tomada×3 + 5 cola + extra
    TOTAL_CYCLES = 3 + (N - 1) * (3 + BRANCH_PENALTY) + 3 + 5 + PIPELINE_DEPTH

    PORT = sys.argv[1] if len(sys.argv) > 1 else "COM4"
    BAUD = int(sys.argv[2]) if len(sys.argv) > 2 else 9600

    print("Programa a cargar:")
    for line in disasm(program):
        print(" ", line)
    print(f"\nCiclos totales para pipeline vacío: {TOTAL_CYCLES}")

    modo = ""
    while modo not in ("c", "p"):
        modo = input("\nModo [c]ontinuo / [p]aso a paso: ").strip().lower()

    SEP  = "─" * 58
    SEP2 = "═" * 58

    with DebugClient(PORT, baud=BAUD) as dbg:
        dbg.load_program(program, base_addr=0)

        if modo == "c":
            # ── Modo continuo ────────────────────────────────────────
            # Ejecuta todos los ciclos de una vez; al salir el pipeline
            # está completamente vacío (los 4 NOP + drenado extra están
            # incluidos en TOTAL_CYCLES).
            print(f"\nEjecutando {TOTAL_CYCLES} ciclos...")
            dbg.run_steps(TOTAL_CYCLES)

            # Ejecutar ciclos extra para asegurar que las escrituras a memoria
            # realizadas en MEM stage queden definitivamente visibles antes de
            # leer (evita race con memorias síncronas / latencias del pipeline).
            print(f"Ejecutando {PIPELINE_DEPTH} ciclos extra para drenado final...")
            dbg.run_steps(PIPELINE_DEPTH)
            
            print(f"\n{SEP2}\n  Resultado final  (pipeline vacío)\n{SEP2}")
            dbg.dump_all(dmem_words=4)

        else:
            # ── Modo paso a paso ─────────────────────────────────────
            # Cada vuelta del bucle envía un solo CMD_STEP por UART y
            # luego vuelca el estado completo del pipeline.
            for ciclo in range(1, TOTAL_CYCLES + 1):
                dbg.step()
                print(f"\n{SEP2}")
                print(f"  Ciclo {ciclo:3d} / {TOTAL_CYCLES}")
                print(SEP2)
                dbg.dump_all(dmem_words=4)
                if ciclo < TOTAL_CYCLES:
                    input(f"  Enter → ciclo {ciclo + 1}  ")

            print(f"\n{SEP}\n  Pipeline vacío — ejecución completa\n{SEP}")

        dbg.run()
