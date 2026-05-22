`timescale 1ns/1ps

module tb_interface;
    reg i_clk;
    reg i_reset;
    reg [7:0] alu_data_in;
    wire [7:0] data_in;
    reg tx_done;
    wire tx_full;
    reg wr;
    wire tx_start;

    // señales de recepcion
    reg rd;
    wire [7:0] rx_data;
    reg [7:0] data_in_rx;
    reg rx_done;
    wire rx_empty;

    // Para FIFO: simulamos una cola de recepción
    reg [7:0] fifo_mem [0:2];
    integer push_idx, pop_idx;

    interface uut (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .alu_data_in(alu_data_in),
        .data_in(data_in),
        .tx_done(tx_done),
        .tx_full(tx_full),
        .wr(wr),
        .tx_start(tx_start),
        .rd(rd),
        .rx_data(rx_data),
        .data_in_rx(data_in_rx),
        .rx_done(rx_done),
        .rx_empty(rx_empty)
    );

    initial i_clk = 0;
    always #5 i_clk = ~i_clk;

    initial begin
        i_reset = 1;
        alu_data_in = 8'h00;
        tx_done = 0;
        wr = 0;
        rd = 0;
        data_in_rx = 8'h00;
        rx_done = 0;
        push_idx = 0;
        pop_idx = 0;
        #20;
        i_reset = 0;
        #10;

        // Inicializa los datos a enviar
        fifo_mem[0] = 8'hA1;
        fifo_mem[1] = 8'hB2;
        fifo_mem[2] = 8'hC3;

        // PUSH: envía los datos al buffer, un ciclo de clock cada uno
        for (push_idx = 0; push_idx < 3; push_idx = push_idx + 1) begin
            data_in_rx = fifo_mem[push_idx];
            rx_done = 1;
            #20; // Espera 20 nanosegundos de simulación (por el timescale 1ns/1ps)
            rx_done = 0;
            #10;
            $display("PUSH %0d: data_in_rx=%h, rx_empty=%b, rx_data=%h", push_idx, data_in_rx, rx_empty, rx_data);
            @(posedge i_clk);
        end

        // POP: lee los datos del buffer, un ciclo de clock cada uno
        for (pop_idx = 0; pop_idx < 3; pop_idx = pop_idx + 1) begin
            rd = 1;
            #30;
            rd = 0;
           #10;  
           $display("POP %0d: rx_data=%h, rx_empty=%b (esperado %h)", pop_idx, rx_data, rx_empty, fifo_mem[pop_idx]);
        end

        $display("TESTBENCH FIFO RECEPCION FINALIZADO");
        $finish;
    end
endmodule

