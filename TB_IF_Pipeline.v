// ============================================================
// TB_IF_Pipeline.v
// Testbench enfocado: sigue una instrucción ADD desde el PC
// hasta el registro IF/ID.
//
// TIMING: los checks se hacen con #1 DESPUÉS del flanco positivo,
// por lo que vemos los valores YA ACTUALIZADOS por ese flanco.
//
// Instrucción bajo prueba:
//   add x3, x1, x2  →  0x002081B3  →  imem[2] (addr 0x08)
// ============================================================
`timescale 1ns / 1ps

module TB_IF_Pipeline;

    // ------ Señales ----------------------------------------
    reg         clk, rst;
    reg         stall;
    reg         branch_taken;
    reg  [31:0] branch_target;

    wire [31:0] pc;
    wire [31:0] if_instruction;
    wire [31:0] if_pc_plus4;

    wire [31:0] id_pc;
    wire [31:0] id_pc_plus4;
    wire [31:0] id_instruction;

    // ------ Instancias -------------------------------------
    IF_Stage u_if (
        .clk           (clk),
        .rst           (rst),
        .stall         (stall),
        .branch_taken  (branch_taken),
        .branch_target (branch_target),
        .pc            (pc),
        .instruction   (if_instruction),
        .pc_plus4      (if_pc_plus4)
    );

    IF_ID_Reg u_if_id (
        .clk            (clk),
        .rst            (rst),
        .stall          (stall),
        .flush          (branch_taken),
        .if_pc          (pc),
        .if_pc_plus4    (if_pc_plus4),
        .if_instruction (if_instruction),
        .id_pc          (id_pc),
        .id_pc_plus4    (id_pc_plus4),
        .id_instruction (id_instruction)
    );

    // ------ Reloj: 10 ns -----------------------------------
    initial clk = 0;
    always  #5 clk = ~clk;

    // ------ Tarea de verificación --------------------------
    task check;
        input [63:0]  ciclo;
        input [31:0]  got;
        input [31:0]  expected;
        input [8*32:1] nombre;
        begin
            if (got === expected)
                $display("    PASS  ciclo=%0d  %-24s = 0x%08h",
                         ciclo, nombre, got);
            else
                $display("    FAIL  ciclo=%0d  %-24s = 0x%08h  (esperado 0x%08h)",
                         ciclo, nombre, got, expected);
        end
    endtask

    // ------ Programa cargado en IF_Stage.v ----------------
    //   imem[0] = 0x00500093  addi x1, x0, 5
    //   imem[1] = 0x00300113  addi x2, x0, 3
    //   imem[2] = 0x002081B3  add  x3, x1, x2  ← seguimos esta
    //   imem[3] = 0x00302023  sw   x3, 0(x0)
    //   imem[4] = 0x00002203  lw   x4, 0(x0)

    integer ciclo;
    initial begin
        rst          = 1;
        stall        = 0;
        branch_taken = 0;
        branch_target= 32'h0;
        ciclo        = 0;

        $display("");
        $display("==============================================");
        $display(" TEST: IF Stage + Registro IF/ID");
        $display(" Seguimos ADD (0x002081B3) por el pipeline");
        $display("==============================================");
        $display("");
        $display(" imem[0]=addi x1  imem[1]=addi x2");
        $display(" imem[2]=ADD      imem[3]=sw");
        $display("");

        // Reset activo 3 ciclos
        repeat(3) @(posedge clk);
        #1; rst = 0;
        // Después de este #1, al próximo flanco el PC ya arranca

        // -----------------------------------------------
        // CICLO 1
        // Flanco actúa con rst=0 por primera vez:
        //   PC: 0 → 4
        //   IF/ID latchea lo que estaba en IF: imem[0]=addi x1
        // Después del #1 vemos los valores YA actualizados
        // -----------------------------------------------
        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  PC busca → IF tiene → IF/ID tiene", ciclo);
        check(ciclo, pc,             32'h0000_0004, "PC"            );
        check(ciclo, if_instruction, 32'h0030_0113, "IF: addi x2"  );  // imem[pc/4]=imem[1]
        check(ciclo, id_instruction, 32'h0050_0093, "ID: addi x1"  );  // latcheó imem[0]
        check(ciclo, id_pc,          32'h0000_0000, "ID: pc"        );

        // -----------------------------------------------
        // CICLO 2
        //   PC: 4 → 8
        //   IF/ID latchea addi x2
        // -----------------------------------------------
        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]", ciclo);
        check(ciclo, pc,             32'h0000_0008, "PC"            );
        check(ciclo, if_instruction, 32'h0020_81B3, "IF: ADD"       );  // imem[2]
        check(ciclo, id_instruction, 32'h0030_0113, "ID: addi x2"  );
        check(ciclo, id_pc,          32'h0000_0004, "ID: pc"        );

        // -----------------------------------------------
        // CICLO 3  ← ADD llega al registro IF/ID
        //   PC: 8 → C
        //   IF/ID latchea ADD
        // -----------------------------------------------
        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  <<< ADD entra en IF/ID >>>", ciclo);
        check(ciclo, pc,             32'h0000_000C, "PC"                    );
        check(ciclo, if_instruction, 32'h0030_2023, "IF: sw"                );  // imem[3]
        check(ciclo, id_instruction, 32'h0020_81B3, "ID: ADD x3,x1,x2"     );  // ← ADD aqui
        check(ciclo, id_pc,          32'h0000_0008, "ID: pc (el de ADD)"    );
        check(ciclo, id_pc_plus4,    32'h0000_000C, "ID: pc+4"              );

        // -----------------------------------------------
        // CICLO 4
        //   PC: C → 10
        //   IF/ID latchea sw (ADD ya avanzó a ID_EX en el procesador real)
        // -----------------------------------------------
        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  ADD avanzó, IF/ID tiene sw ahora", ciclo);
        check(ciclo, pc,             32'h0000_0010, "PC"            );
        check(ciclo, id_instruction, 32'h0030_2023, "ID: sw"        );

        // -----------------------------------------------
        // CICLOS 5-6: STALL
        // PC y IF/ID se congelan en los valores del ciclo 4
        // -----------------------------------------------
        stall = 1;
        $display("");
        $display("--- STALL activado (simula load-use hazard) ---");

        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  STALL=1, todo congelado", ciclo);
        check(ciclo, pc,             32'h0000_0010, "PC (congelado)"         );
        check(ciclo, id_instruction, 32'h0030_2023, "ID: sw (congelada)"     );

        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  STALL=1, sigue congelado", ciclo);
        check(ciclo, pc,             32'h0000_0010, "PC (congelado)"         );
        check(ciclo, id_instruction, 32'h0030_2023, "ID: sw (congelada)"     );

        stall = 0;
        $display("--- STALL desactivado ---");
        $display("");

        // -----------------------------------------------
        // CICLO 7: un ciclo normal antes del branch
        //   PC: 10 → 14
        // -----------------------------------------------
        @(posedge clk); #1; ciclo = ciclo + 1;
        $display("[Ciclo %0d]  normal, luego viene branch", ciclo);
        check(ciclo, pc, 32'h0000_0014, "PC");

        // -----------------------------------------------
        // CICLO 8: BRANCH TAKEN
        // Al flanco: PC ← branch_target = 0x00
        //            IF/ID ← NOP (flush activo)
        // -----------------------------------------------
        branch_taken  = 1;
        branch_target = 32'h0000_0000;
        $display("--- BRANCH TAKEN → salta a 0x00000000 ---");

        @(posedge clk); #1; ciclo = ciclo + 1;
        branch_taken = 0;
        $display("[Ciclo %0d]  post-branch", ciclo);
        check(ciclo, pc,             32'h0000_0000, "PC (jumpeó a target)"   );
        check(ciclo, id_instruction, 32'h0000_0013, "ID: NOP (flush)"        );

        $display("");
        $display("==============================================");
        $display(" FIN — si todo es PASS el hardware está OK");
        $display("==============================================");
        $finish;
    end

    initial begin
        $dumpfile("if_pipeline.vcd");
        $dumpvars(0, TB_IF_Pipeline);
    end

endmodule
