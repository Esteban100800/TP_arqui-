// Top-level de síntesis para Basys3 (XC7A35T-CPG236)
// Programa cargado en IF_Stage:
//   addi x1, x0, 5   → x1 = 5
//   addi x2, x0, 3   → x2 = 3
//   add  x3, x1, x2  → x3 = 8  ← este resultado se muestra en LEDs
// Resultado esperado: led = 8'd8 = 00001000 → LD3 encendido
module RISCV_Board_Test (
    input  wire       clk,   // W5  - 100 MHz Basys3
    input  wire       rst,   // T18 - BTNC (botón central, activo alto)
    output reg  [7:0] led    // LD7..LD0
);

    wire [31:0] wb_result;
    wire [4:0]  wb_rd;
    wire        wb_we;

    RISCV_Top u_cpu (
        .clk       (clk),
        .rst       (rst),
        .wb_result (wb_result),
        .wb_rd     (wb_rd),
        .wb_we     (wb_we)
    );

    // Captura el valor de x3 (rd==3) cuando WB lo escribe
    always @(posedge clk) begin
        if (rst)
            led <= 8'b0;
        else if (wb_we && wb_rd == 5'd3)
            led <= wb_result[7:0];
    end

endmodule
