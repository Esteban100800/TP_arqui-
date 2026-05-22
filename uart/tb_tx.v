`timescale 1ns/1ps

module tb_transmitter;
    reg i_clk;
    reg i_reset;
    reg tx_start;
    reg [7:0] data_in;
    wire baud_tick;
    wire tx;
    wire tx_done;

    transmitter uut (
        .i_clk(i_clk),
        .i_reset(i_reset),
        .tx(tx),
        .baud_tick(baud_tick),
        .data_in(data_in),
        .tx_start(tx_start),
        .tx_done(tx_done)
    );

    baud_rate_generator #(
        .CLOCK_FREQ(100000000),
        .BAUD_RATE(9600)
    ) baud_gen_inst (
        .clk(i_clk),
        .reset(i_reset),
        .baud_tick(baud_tick)
    );

    initial i_clk = 0;
    always #5 i_clk = ~i_clk;

    reg [7:0] datos_a_transmitir [0:2];
    integer i, tick;
    integer baud_count= 0;

    initial begin
        i_reset = 1;
        tx_start = 0;
        data_in = 8'b0;
        datos_a_transmitir[0] = 8'b11001101;
        datos_a_transmitir[1] = 8'b10101010;
        datos_a_transmitir[2] = 8'b11110000;
        #20;
        i_reset = 0;
        #100;

        for (i = 0; i < 3; i = i + 1) begin
            data_in = datos_a_transmitir[i];
            tx_start = 1;
            @(posedge baud_tick);
            tx_start = 0;

            // Muestra el estado cada 16 ticks
            for (tick = 0; tick < 200; tick = tick + 1) begin
                @(posedge baud_tick);
                if (tick % 16 == 0) begin
                    $display("[STATE] tick=%d tx=%b, tx_done=%b, state=%b, tick_counter=%d, bit_index=%d, data_in=%b",
                        tick, tx, tx_done, uut.state, uut.tick_counter, uut.bit_index, uut.data_in, baud_count);
                end
            end
        end

        $display("TESTBENCH FINALIZADO");
        $finish;
    end

always @(posedge i_clk) begin
    baud_count <= baud_count + 1;
end

endmodule

