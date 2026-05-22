`timescale 1ns/1ps

module tb_receiver;
    reg i_clk;
    reg i_reset;
    reg rx;
    wire baud_tick;
    wire [7:0] data_out;
    wire data_ready;

    receiver uut (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .rx(rx),
        .baud_tick(baud_tick),
        .data_out(data_out),
        .data_ready(data_ready)
    );

    // Instancia del generador de baud rate
    baud_rate_generator #(
        .CLOCK_FREQ(100000000),
        .BAUD_RATE(9600)
    ) baud_gen_inst (
        .clk(i_clk),
        .reset(i_reset),
        .baud_tick(baud_tick)
    );

    // Genera el clock
    initial i_clk = 0;
    always #5 i_clk = ~i_clk;

    reg [7:0] datos_a_enviar [0:7];
    integer j;

    initial begin
        i_reset = 1;
        rx = 1;
        datos_a_enviar[0] = 8'b11001101;
        datos_a_enviar[1] = 8'b10101010;
        datos_a_enviar[2] = 8'b11110000;
        datos_a_enviar[3] = 8'b00001111;
        datos_a_enviar[4] = 8'b00110011;
        datos_a_enviar[5] = 8'b01010101;
        datos_a_enviar[6] = 8'b10011001;
        datos_a_enviar[7] = 8'b11111111;
        #20;
        i_reset = 0;
        #100;
        $display("[BAUD_GEN] DIVISOR = %d", baud_gen_inst.DIVISOR);
        $display("[BAUD_GEN] Estado inicial: counter=%d, baud_tick=%b", baud_gen_inst.counter, baud_tick);
        for (j = 0; j < 8; j = j + 1) begin
            $display("\n[WAIT_START] Estado inicial: rx=%b, data_out=%b, data_ready=%b, state=%b", rx, data_out, data_ready, uut.state);
            // Enviar start bit
            rx = 0;
            $display("[WAIT_START] Enviando start bit... state=%b", uut.state);
            repeat(8) @(posedge baud_tick);
            $display("[WAIT_START] Fin de start bit, rx=%b, data_out=%b, data_ready=%b, state=%b", rx, data_out, data_ready, uut.state);
            // Enviar los bits de datos
            $display("[RECEIVE_DATA] Comienza envío de bits de datos... state=%b", uut.state);
            for (integer i = 0; i < 8; i = i + 1) begin
                rx = datos_a_enviar[j][i];
                repeat(16) @(posedge baud_tick);
                $display("[RECEIVE_DATA] Byte %0d Bit %0d enviado: %b | shift_reg=%b | data_out=%b | data_ready=%b | state=%b", j, i, rx, uut.shift_reg, data_out, data_ready, uut.state);
            end
            // Enviar stop bit
            rx = 1;
            $display("[STOP_BIT] Enviando stop bit... state=%b", uut.state);
            repeat(16) @(posedge baud_tick);
            $display("[STOP_BIT] Fin de stop bit, shift_reg=%b | data_out=%b | data_ready=%b | state=%b", uut.shift_reg, data_out, data_ready, uut.state);
            repeat(16) @(posedge baud_tick);
            $display("[RESULTADO FINAL] Byte %0d: shift_reg=%b | data_out=%b | data_ready=%b | state=%b", j, uut.shift_reg, data_out, data_ready, uut.state);
        end
        $finish;
    end


endmodule
