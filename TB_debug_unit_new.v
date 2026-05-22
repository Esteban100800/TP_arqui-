// ============================================================
// TB_debug_unit_new.v
//
// Testbench para debug_unit_new en aislamiento.
// Simula la interfaz UART a nivel de byte (no bit-serial)
// para mayor velocidad de simulación.
//
// Flujo de test:
//   1. Cargar 2 instrucciones RISC-V + HALT por UART
//   2. Entrar a modo debug
//   3. Hacer 2 steps → recibir dump de pipeline (53 bytes c/u)
//   4. Terminar debug → volver a IDLE
// ============================================================
`timescale 1ns/1ps

module TB_debug_unit_new;

    // --------------------------------------------------------
    // Parámetros del DUT
    // --------------------------------------------------------
    localparam NB_ID_EX   = 128;
    localparam NB_EX_MEM  = 128;
    localparam NB_MEM_WB  = 96;
    localparam NB_WB_ID   = 40;
    localparam NB_CONTROL = 32;

    // Total bytes enviados por dump:
    // NB_ID_EX/8 + NB_EX_MEM/8 + NB_MEM_WB/8 + NB_WB_ID/8 + NB_CONTROL/8
    // = 16 + 16 + 12 + 5 + 4 = 53 bytes

    // --------------------------------------------------------
    // Señales
    // --------------------------------------------------------
    reg         clk, rst_n;
    reg  [7:0]  rx_data;
    reg         rx_valid;
    wire [7:0]  tx_data;
    wire        tx_start;
    reg         tx_done;

    wire        cpu_halt;
    wire        cpu_step;
    wire [31:0] imem_addr;
    wire [31:0] imem_wdata;
    wire        imem_we;
    reg         i_end;

    // Buses de pipeline con valores fijos para la simulación
    reg [NB_ID_EX  -1:0] id_ex_bus;
    reg [NB_EX_MEM -1:0] ex_mem_bus;
    reg [NB_MEM_WB -1:0] mem_wb_bus;
    reg [NB_WB_ID  -1:0] wb_id_bus;
    reg [NB_CONTROL-1:0] ctrl_bus;

    // --------------------------------------------------------
    // DUT
    // --------------------------------------------------------
    debug_unit_new #(
        .NB_ID_EX  (NB_ID_EX),
        .NB_EX_MEM (NB_EX_MEM),
        .NB_MEM_WB (NB_MEM_WB),
        .NB_WB_ID  (NB_WB_ID),
        .NB_CONTROL(NB_CONTROL)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_data    (rx_data),
        .rx_valid   (rx_valid),
        .tx_data    (tx_data),
        .tx_start   (tx_start),
        .tx_done    (tx_done),
        .cpu_halt   (cpu_halt),
        .cpu_step   (cpu_step),
        .imem_addr  (imem_addr),
        .imem_wdata (imem_wdata),
        .imem_we    (imem_we),
        .i_end      (i_end),
        .id_ex_bus  (id_ex_bus),
        .ex_mem_bus (ex_mem_bus),
        .mem_wb_bus (mem_wb_bus),
        .wb_id_bus  (wb_id_bus),
        .ctrl_bus   (ctrl_bus)
    );

    // --------------------------------------------------------
    // Reloj: 50 MHz (período 20 ns)
    // --------------------------------------------------------
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // --------------------------------------------------------
    // Modelo comportamental del transmisor UART:
    // tx_done llega TX_DELAY ciclos después de tx_start
    // --------------------------------------------------------
    localparam TX_DELAY = 20;
    integer tx_countdown;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_countdown <= 0;
            tx_done      <= 1'b0;
        end else begin
            tx_done <= 1'b0; // default: sin pulso
            if (tx_start) begin
                tx_countdown <= TX_DELAY;
            end else if (tx_countdown > 0) begin
                tx_countdown <= tx_countdown - 1;
                if (tx_countdown == 1)
                    tx_done <= 1'b1; // pulso de 1 ciclo
            end
        end
    end

    // --------------------------------------------------------
    // Tarea: enviar un byte por "UART RX" (byte ya decodificado)
    // --------------------------------------------------------
    task send_byte;
        input [7:0] data;
        begin
            @(negedge clk);
            rx_data  = data;
            rx_valid = 1'b1;
            @(negedge clk);
            rx_valid = 1'b0;
            repeat (5) @(posedge clk); // inter-byte gap
        end
    endtask

    // --------------------------------------------------------
    // Monitor de eventos
    // --------------------------------------------------------
    integer byte_count;
    initial byte_count = 0;

    always @(posedge clk) begin
        if (imem_we)
            $display("[T=%7t] IMEM WRITE  addr=0x%08X  data=0x%08X",
                     $time, imem_addr, imem_wdata);

        if (cpu_step)
            $display("[T=%7t] CPU_STEP pulse emitido", $time);

        if (tx_start) begin
            byte_count = byte_count + 1;
            $display("[T=%7t] TX byte #%0d = 0x%02X  (cpu_halt=%b)",
                     $time, byte_count, tx_data, cpu_halt);
        end
    end

    // --------------------------------------------------------
    // Estímulo principal
    // --------------------------------------------------------
    initial begin
        $dumpfile("TB_debug_unit_new.vcd");
        $dumpvars(0, TB_debug_unit_new);

        // Valores de pipeline estáticos para la simulación
        // ID/EX: pc=4, rs1=10, rs2=11, imm=255
        id_ex_bus  = {32'h00000004, 32'h0000000A, 32'h0000000B, 32'h000000FF};
        // EX/MEM: pc+4=8, alu=15, rs2_fwd=11, btgt=0
        ex_mem_bus = {32'h00000008, 32'h0000000F, 32'h0000000B, 32'h00000000};
        // MEM/WB: pc+4=12, alu=15, mdata=0
        mem_wb_bus = {32'h0000000C, 32'h0000000F, 32'h00000000};
        // WB→ID: result=15, rd=x1, we=1
        wb_id_bus  = {32'h0000000F, 5'd1, 1'b1, 2'b00};
        // CTRL: rd=x1, rs1=x0, rs2=x0, alu_op=ADD, alu_src=imm, reg_write=1
        ctrl_bus   = 32'h00920200;

        rst_n    = 1'b0;
        rx_data  = 8'h00;
        rx_valid = 1'b0;
        i_end    = 1'b0;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (3) @(posedge clk);

        // ------------------------------------------------
        // Fase 1: cargar instrucciones
        // ------------------------------------------------
        $display("\n=== Cargando instrucciones ===");
        send_byte(8'h01); // CMD_LOAD_INSTR

        // ADDI x1, x0, 1  → 32'h00100093 (enviado MSB primero)
        $display("Instrucción 1: ADDI x1,x0,1 (0x00100093)");
        send_byte(8'h00); send_byte(8'h10); send_byte(8'h00); send_byte(8'h93);

        // ADDI x2, x0, 2  → 32'h00200113
        $display("Instrucción 2: ADDI x2,x0,2 (0x00200113)");
        send_byte(8'h00); send_byte(8'h20); send_byte(8'h01); send_byte(8'h13);

        // HALT
        $display("HALT (0xFFFFFFFF)");
        send_byte(8'hFF); send_byte(8'hFF); send_byte(8'hFF); send_byte(8'hFF);

        repeat (10) @(posedge clk);

        // ------------------------------------------------
        // Fase 2: entrar a modo debug
        // ------------------------------------------------
        $display("\n=== Entrando a modo debug ===");
        send_byte(8'h02); // CMD_ENTER_DEBUG
        repeat (5) @(posedge clk);

        // ------------------------------------------------
        // Fase 3: step 1
        // ------------------------------------------------
        $display("\n=== Step 1 ===");
        byte_count = 0;
        send_byte(8'h08); // CMD_STEP

        // Esperar que se envíen los 53 bytes (53 * TX_DELAY * 2 ≈ 2200 ciclos)
        repeat (2500) @(posedge clk);
        $display("Bytes enviados en step 1: %0d (esperado 53)", byte_count);

        // ------------------------------------------------
        // Fase 4: step 2
        // ------------------------------------------------
        $display("\n=== Step 2 ===");
        byte_count = 0;
        send_byte(8'h08); // CMD_STEP
        repeat (2500) @(posedge clk);
        $display("Bytes enviados en step 2: %0d (esperado 53)", byte_count);

        // ------------------------------------------------
        // Fase 5: terminar modo debug
        // ------------------------------------------------
        $display("\n=== Fin de modo debug ===");
        byte_count = 0;
        send_byte(8'h10); // CMD_END_DEBUG
        repeat (2500) @(posedge clk);
        $display("Bytes enviados al terminar debug: %0d (esperado 53)", byte_count);

        // ------------------------------------------------
        // Fase 6: probar modo continuo
        // ------------------------------------------------
        repeat (10) @(posedge clk);
        $display("\n=== Modo continuo (sin UART, disparo directo de CMD) ===");
        byte_count = 0;

        // Primero volver a cargar instrucciones (estamos en IDLE)
        send_byte(8'h01); // CMD_LOAD_INSTR
        send_byte(8'h00); send_byte(8'h10); send_byte(8'h00); send_byte(8'h93);
        send_byte(8'hFF); send_byte(8'hFF); send_byte(8'hFF); send_byte(8'hFF);

        // Entrar en modo continuo
        send_byte(8'h04); // CMD_CONTINUOUS
        repeat (20) @(posedge clk);

        // Simular fin de programa
        $display("Disparando i_end...");
        @(negedge clk); i_end = 1'b1;
        @(negedge clk); i_end = 1'b0;

        repeat (2500) @(posedge clk);
        $display("Bytes enviados en modo continuo: %0d (esperado 53)", byte_count);

        $display("\n=== Test finalizado ===");
        $finish;
    end

endmodule
