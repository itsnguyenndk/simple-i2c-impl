//run at 1hz

module top(
    input clk,
    input btn_s1,
    input btn_s2,
    inout wire sda,
    inout wire scl,

    output [5:0] led_n // i2c status
);
    reg scl_out, sda_out;
    assign sda = sda_out ? 1'bz : 1'b0;
    assign scl = scl_out ? 1'bz : 1'b0;

    wire rst_n;
    assign rst_n = btn_s1;

    //clock slower
    localparam COUNT_THRESHOLD = 27_000_000 - 25'b1; //27mhz / 1hz count from 0 so minus 1
    reg [24:0] clk_cnt;
    wire tick = (clk_cnt == COUNT_THRESHOLD); // 

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) clk_cnt <= 25'b0;
        else if (tick) clk_cnt <= 25'b0;
        else clk_cnt <= clk_cnt + 25'b1;
    end


    //state declaration
    localparam [2:0]
    IDLE = 0,
    START = 1,
    WRITE = 2,
    ACK = 3,
    STOP = 4;

    reg [2:0] state;
    reg [1:0] phase;
    reg got_ack;
    reg [2:0] bit_cnt;

    //MPU-6050 RW addr
    localparam [7:0] WRITE_ADDR = 8'hD0; // 0x68 + 0
    localparam [7:0] READ_ADDR = 8'D1; // 

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= IDLE;
            phase   <= 2'd0;
            bit_cnt <= 3'd7;
            got_ack <= 1'b0;
            scl_out <= 1'b1;
            sda_out <= 1'b1;
        end else if (state == IDLE) begin
            scl_out <= 1'b1;
            sda_out <= 1'b1;
            phase   <= 2'd0;
            bit_cnt <= 3'd7;
            if (!btn_s2) begin
                got_ack <= 1'b0;
                state   <= START;
            end
        end else if (tick) begin
            case (state)
                START:
                case (phase)
                    2'd0: begin
                        scl_out <= 1'b1;
                        sda_out <= 1'b1;
                        phase   <= 2'd1;
                    end

                    2'd1: begin
                        sda_out <= 1'b0; //pull sda low while scl high to start
                        phase   <= 2'd2;
                    end

                    2'd2: begin
                        scl_out <= 1'b0; // pull scl low to prep
                        phase   <= 2'd0; // reset phase
                        state   <= WRITE;
                    end
                endcase

                WRITE:
                case (phase)
                    2'd0: begin
                        scl_out <= 1'b0; // pull scl low to write
                        sda_out <= WRITE_ADDR [bit_cnt];
                        phase <= 2'd1;
                    end
                    2'd1: begin
                        scl_out <= 1'b1; //pull high for slave to read
                        phase <= 2'd2;
                    end
                    2'd2: begin
                        scl_out <= 1'b0;
                        phase <= 2'd0;
                        if (bit_cnt == 3'b0) state <= ACK;
                        else bit_cnt <= bit_cnt - 3'd1;
                    end
                endcase

                ACK:
                case (phase)
                    2'd0: begin
                        scl_out <= 1'b0;
                        sda_out <= 1'b1; // release sda so that slave can ack
                        phase <= 2'd1;
                    end
                    2'd1: begin
                        scl_out <= 1'b1; // scl rises to read
                        phase <= 2'd2;
                    end
                    2'd2: begin
                        if (sda == 1'b0) begin
                            got_ack <= 1'b1;
                            state <= STOP;
                        end
                        phase <= 2'd3;
                    end
                    2'd3: begin
                        scl_out <= 1'b0;
                        phase <= 2'd0;
                        state <= STOP;
                    end
                endcase

                STOP: begin
                    case (phase)
                        2'd0: begin
                            scl_out <= 1'b0;
                            sda_out <= 1'b0; // Ensure SDA starts low
                            phase <= 2'd1;
                        end
                        2'd1: begin
                            scl_out <= 1'b1; // Raise SCL high first
                            sda_out <= 1'b0;
                            phase <= 2'd2;
                        end
                        2'd2: begin
                            scl_out <= 1'b1;
                            sda_out <= 1'b1;
                            phase <= 2'd3;
                        end
                        2'd3: begin
                            phase <= 2'd0;
                            state <= IDLE;
                        end
                    endcase
                end

                default: state <= IDLE;
            endcase
        end
    end

    assign led_n = ~{state[2:0], got_ack, ~sda, ~scl};

endmodule