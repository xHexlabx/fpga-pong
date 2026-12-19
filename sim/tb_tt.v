`timescale 1ns/1ps

module tb_tt;

    reg        clk = 1'b0;
    always #20 clk = ~clk;

    reg        rst_n = 1'b0;
    reg  [7:0] ui_in = 8'h00;
    wire [7:0] uo_out, uio_out, uio_oe;

    tt_um_hextex_pong dut (
        .ui_in(ui_in), .uo_out(uo_out), .uio_in(8'h00), .uio_out(uio_out),
        .uio_oe(uio_oe), .ena(1'b1), .clk(clk), .rst_n(rst_n)
    );

    integer errors = 0;

    wire       hs = uo_out[7];
    wire       vs = uo_out[3];
    wire [1:0] pr = {uo_out[0], uo_out[4]};
    wire [1:0] pg = {uo_out[1], uo_out[5]};
    wire [1:0] pb = {uo_out[2], uo_out[6]};

    wire [9:0] ball_x  = dut.u_pong.ball_x;
    wire [9:0] ball_y  = dut.u_pong.ball_y;
    wire [9:0] padl_y  = dut.u_pong.padl_y;
    wire [9:0] padr_y  = dut.u_pong.padr_y;
    wire [3:0] score_l = dut.u_pong.score_l;
    wire [3:0] score_r = dut.u_pong.score_r;
    wire       miss    = dut.u_pong.coll_l | dut.u_pong.coll_r;

    reg        gp_en = 0;
    reg [11:0] gp_value = 0;
    integer    gp_counter = 0, cycle, data_index;
    reg [23:0] data_reg;

    always @(posedge hs) begin               // hsync going inactive: a line starts
        if (gp_en) begin
            cycle      = gp_counter % 400;
            gp_counter = gp_counter + 1;
            data_reg   = {gp_value, 12'h000};
            data_index = (cycle < 49) ? (cycle >> 1) : 0;
            ui_in[5]   = (cycle < 48) ? (cycle % 2) : 0;          // clock
            ui_in[6]   = data_reg[data_index];                    // data
            ui_in[4]   = (cycle == 49);                           // latch
        end
    end

    task gamepad_hold(input [11:0] v, input integer packets);
        begin
            gp_value = v;
            repeat (packets + 1) @(posedge ui_in[4]);
            repeat (8) @(posedge clk);
        end
    endtask

    integer px = 0, py = 0;

    localparam DIGIT_L_X = 283, DIGIT_R_X = 332, DIGIT_Y = 16;

    reg  [3:0] rf_digit = 0;
    reg  [2:0] rf_row = 0;
    wire [4:0] rf_bits;
    reg  [4:0] font_tab [0:69];
    integer    fi;
    digit_font u_ref_font (.digit(rf_digit), .row(rf_row), .row_bits(rf_bits));
    initial
        for (fi = 0; fi < 70; fi = fi + 1) begin
            rf_digit = fi / 7;
            rf_row   = fi % 7;
            #1 font_tab[fi] = rf_bits;
        end

    function [5:0] expected;
        input integer fx, fy;
        integer   row, col;
        reg [4:0] bits;
        reg       digit;
        begin
            digit = 1'b0;
            if (fy >= DIGIT_Y && fy < DIGIT_Y + 35) begin
                row = (fy - DIGIT_Y) / 5;
                if (fx >= DIGIT_L_X && fx < DIGIT_L_X + 25) begin
                    bits  = font_tab[score_l * 7 + row];
                    col   = (fx - DIGIT_L_X) / 5;
                    digit = bits[4 - col];
                end else if (fx >= DIGIT_R_X && fx < DIGIT_R_X + 25) begin
                    bits  = font_tab[score_r * 7 + row];
                    col   = (fx - DIGIT_R_X) / 5;
                    digit = bits[4 - col];
                end
            end
            if (fx >= 640 || fy >= 480)
                expected = 6'b00_00_00;                         // blanking
            else if (fx >= ball_x && fx < ball_x + 8 && fy >= ball_y && fy < ball_y + 8)
                expected = 6'b11_00_00;                         // ball
            else if ((fx >= 32  && fx < 42  && fy >= padl_y && fy < padl_y + 48) ||
                     (fx >= 598 && fx < 607 && fy >= padr_y && fy < padr_y + 48) || digit)
                expected = 6'b11_11_11;                         // paddles, score
            else if ((fx == 319 || fx == 320) && (fy / 16) % 2 == 1)
                expected = 6'b01_01_01;                         // net
            else
                expected = 6'b00_00_00;
        end
    endfunction

    reg     started = 1'b0;
    reg     hs_d = 1'b1, vs_d = 1'b1;
    reg     h_locked = 1'b0, v_locked = 1'b0;
    integer hs_low = 0, vs_low = 0, lines = 0;
    integer hs_seen = 0, vs_seen = 0, sync_bad = 0;

    reg          chk_req = 0, chk_on = 0;
    reg [8*40:1] chk_name;
    integer      fd = 0, chk_bad = 0, chk_pix = 0, n_red = 0, n_white = 0, n_grey = 0;
    reg [5:0]    want;

    always @(posedge clk) begin
        if (started && hs_d === 1'b0 && hs === 1'b1) begin
            if (h_locked && (px != 752 || hs_low != 96)) sync_bad = sync_bad + 1;
            px = 752;
            h_locked = 1'b1;
            hs_seen  = hs_seen + 1;
            lines    = lines + 1;
        end
        if (started && vs_d === 1'b0 && vs === 1'b1) begin
            if (v_locked && (px != 0 || py != 492 || vs_low != 2 * 800 || lines != 525))
                sync_bad = sync_bad + 1;
            py = 492;
            v_locked = h_locked;
            vs_seen  = vs_seen + 1;
            lines    = 0;
        end
        hs_low = (hs === 1'b0) ? hs_low + 1 : 0;
        vs_low = (vs === 1'b0) ? vs_low + 1 : 0;
        hs_d = hs;
        vs_d = vs;

        if (chk_req && v_locked && px == 0 && py == 0) begin
            chk_req = 0; chk_on = 1;
            chk_bad = 0; chk_pix = 0; n_red = 0; n_white = 0; n_grey = 0;
            fd = $fopen({"../sim/out/", chk_name, ".ppm"}, "wb");
            $fwrite(fd, "P6\n640 480\n255\n");
        end
        if (chk_on) begin
            want = expected(px, py);
            if ({pr, pg, pb} !== want) begin
                if (chk_bad < 5)
                    $display("FAIL %0s: (%0d,%0d) pins give %b, expected %b",
                             chk_name, px, py, {pr, pg, pb}, want);
                chk_bad = chk_bad + 1;
            end
            if (px < 640 && py < 480) begin
                $fwrite(fd, "%c%c%c", pr * 8'd85, pg * 8'd85, pb * 8'd85);
                chk_pix = chk_pix + 1;
                if ({pr, pg, pb} == 6'b11_00_00) n_red   = n_red + 1;
                if ({pr, pg, pb} == 6'b11_11_11) n_white = n_white + 1;
                if ({pr, pg, pb} == 6'b01_01_01) n_grey  = n_grey + 1;
            end
            if (px == 799 && py == 524) begin
                chk_on = 0;
                $fclose(fd);
            end
        end

        if (px == 799) begin
            px = 0;
            py = (py == 524) ? 0 : py + 1;
        end else
            px = px + 1;
    end

    task check_frame(input [8*40:1] name);
        begin
            chk_name = name;
            chk_req  = 1;
            wait (chk_on);
            wait (!chk_on);
            if (chk_bad != 0 || chk_pix != 640 * 480) begin
                $display("FAIL frame %0s: %0d samples differ (%0d pixels read)", name, chk_bad, chk_pix);
                errors = errors + 1;
            end else
                $display("ok   frame %0s: all 800x525 samples match (ball %0d px, white %0d px, net %0d px)",
                         name, n_red, n_white, n_grey);
        end
    endtask

    reg     rst_was = 1'b0;
    integer n_new = 0;
    integer sv_bx = 0, sv_by = 0, sv_pl = 0, sv_pr = 0, sv_sl = 0, sv_sr = 0;

    always @(posedge vs) begin
        if (rst_was === 1'b1 && dut.btn_reset === 1'b0) begin
            n_new = n_new + 1;
            sv_bx = ball_x;  sv_by = ball_y;
            sv_pl = padl_y;  sv_pr = padr_y;
            sv_sl = score_l; sv_sr = score_r;
        end
        rst_was = dut.btn_reset;
    end

    task frames(input integer n);
        begin
            repeat (n) @(posedge vs);
            @(negedge clk);
        end
    endtask

    task expect_eq(input [8*40:1] what, input integer got, input integer want);
        if (got !== want) begin
            $display("FAIL %0s: got %0d, expected %0d", what, got, want);
            errors = errors + 1;
        end else
            $display("ok   %0s: %0d", what, got);
    endtask

    task expect_new_game(input [8*40:1] what, input integer n_before);
        integer n;
        begin
            n = 0;
            while (n_new == n_before && n < 12) begin frames(1); n = n + 1; end
            if (n_new != n_before + 1 || sv_by != 236 || (sv_bx != 42 && sv_bx != 590) ||
                sv_pl != 216 || sv_pr != 216 || sv_sl != 0 || sv_sr != 0) begin
                $display("FAIL %0s: %0d new game(s), ball (%0d,%0d) paddles %0d/%0d score %0d-%0d",
                         what, n_new - n_before, sv_bx, sv_by, sv_pl, sv_pr, sv_sl, sv_sr);
                errors = errors + 1;
            end else
                $display("ok   %0s: new game, served from x=%0d at 0-0", what, sv_bx);
        end
    endtask

    task finish_up;
        begin
            $display("hsync pulses %0d, vsync pulses %0d, timing faults %0d", hs_seen, vs_seen, sync_bad);
            if (sync_bad != 0 || vs_seen < 30 || hs_seen < vs_seen * 525 - 525) begin
                $display("FAIL: sync on uo_out[7] / uo_out[3] is wrong"); errors = errors + 1;
            end
            if (uio_out !== 8'h00 || uio_oe !== 8'h00) begin
                $display("FAIL: uio pins driven"); errors = errors + 1;
            end
            if (errors == 0) $display("PASS");
            else             $display("FAILED with %0d errors", errors);
            $finish;
        end
    endtask

    integer y0, n, f, n0;

    initial begin
        repeat (10) @(posedge clk);
        rst_n = 1;
        started = 1;

        expect_new_game("power-on reset", 0);
        check_frame("tt_serve");
        expect_eq("ball pixels", n_red, 64);
        expect_eq("net pixels", n_grey, 2 * 240);

        frames(1);
        y0 = padl_y;
        ui_in[1] = 1;                       // down
        frames(5);
        ui_in[1] = 0;
        expect_eq("switch down, 5 frames", padl_y, y0 + 15);
        frames(2);
        expect_eq("switch down released", padl_y, y0 + 15);

        ui_in[0] = 1;                       // up
        frames(8);
        ui_in[0] = 0;
        expect_eq("switch up, 8 frames", padl_y, y0 + 15 - 24);
        frames(2);
        expect_eq("switch up released", padl_y, y0 + 15 - 24);

        gp_en = 1;
        gamepad_hold(12'h000, 1);
        if (!dut.pad_present) begin $display("FAIL: gamepad not seen"); errors = errors + 1; end
        else                        $display("ok   gamepad seen");

        frames(1);
        y0 = padl_y;
        gamepad_hold(12'h020, 3);           // down
        gamepad_hold(12'h000, 1);
        frames(2);
        n = padl_y - y0;
        if (n < 6 || n % 3 != 0) begin
            $display("FAIL gamepad down: paddle moved %0d", n); errors = errors + 1;
        end else
            $display("ok   gamepad down: paddle moved %0d", n);
        y0 = padl_y;
        frames(2);
        expect_eq("gamepad down released", padl_y, y0);

        gamepad_hold(12'h010, 3);           // up
        gamepad_hold(12'h000, 1);
        frames(2);
        n = y0 - padl_y;
        if (n < 6 || n % 3 != 0) begin
            $display("FAIL gamepad up: paddle moved %0d", n); errors = errors + 1;
        end else
            $display("ok   gamepad up: paddle moved %0d", n);

        check_frame("tt_rally");

        n0 = n_new;
        gamepad_hold(12'h008, 2);           // start
        gamepad_hold(12'h000, 1);
        expect_new_game("gamepad start", n0);

        frames(10);                         // ball under way again
        n0 = n_new;
        gamepad_hold(12'h004, 2);           // select
        gamepad_hold(12'h000, 1);
        expect_new_game("gamepad select", n0);
        @(negedge clk);
        gp_en = 0;
        ui_in[6:4] = 3'b000;

        if ($test$plusargs("quick")) begin
            $display("+quick: stopping before the points are played");
            finish_up;
        end

        frames(1);
        ui_in[0] = 1;
        f = 0;
        while (score_l == 0 && score_r == 0 && f < 2000) begin frames(1); f = f + 1; end
        ui_in[0] = 0;
        if (score_l + score_r != 1) begin
            $display("FAIL: no point after %0d frames (score %0d-%0d)", f, score_l, score_r);
            errors = errors + 1;
        end else
            $display("ok   a point after %0d frames: score %0d-%0d", f, score_l, score_r);
        frames(2);
        check_frame("tt_score");

        frames(1);
        n0 = n_new;
        ui_in[7] = 1;
        frames(4);
        expect_eq("ui_in[7] on: btn_reset", dut.btn_reset, 1);
        expect_eq("ui_in[7] on: no serve yet", n_new - n0, 0);
        ui_in[7] = 0;
        expect_new_game("ui_in[7]", n0);

        ui_in[0] = 1;
        f = 0;
        while (!miss && f < 2000) begin frames(1); f = f + 1; end
        ui_in[0] = 0;
        if (!miss) begin
            $display("FAIL: no miss after %0d frames", f); errors = errors + 1;
        end
        n0 = n_new;
        rst_n = 0;
        repeat (10) @(posedge clk);
        rst_n = 1;
        expect_new_game("rst_n pulse, 10 clocks, miss pending", n0);
        check_frame("tt_after_reset");

        finish_up;
    end

endmodule
