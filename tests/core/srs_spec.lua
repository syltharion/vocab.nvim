-- tests/core/srs_spec.lua
-- Tests for vocab.core.srs — SM-2 Spaced Repetition Algorithm (纯函数，无 mock)
-- Covers: US-008 AC1-AC6, BC-015

local srs = require("vocab.core.srs")

describe("vocab.core.srs", function()

  -- ============================================================
  -- calculate() — SM-2 算法核心
  -- ============================================================
  describe("calculate()", function()

    -- US-008 AC3: SM-2 算法更新 ease_factor、interval、next_review
    describe("quality < 3 (incorrect answer)", function()
      it("test_srs_quality_0_AC3 — quality=0 resets repetitions to 0", function()
        local _, _, new_reps = srs.calculate(0, 3, 2.5, 10)
        assert.equals(0, new_reps)
      end)

      it("test_srs_quality_2_AC3 — quality=2 resets repetitions to 0", function()
        local _, _, new_reps = srs.calculate(2, 5, 2.5, 30)
        assert.equals(0, new_reps)
      end)

      it("test_srs_quality_lt3_interval_AC3 — quality<3 sets interval to 1", function()
        local _, new_interval = srs.calculate(1, 3, 2.5, 10)
        assert.equals(1, new_interval)
      end)

      it("test_srs_ef_floor_AC3 — ease_factor does not go below 1.3", function()
        local new_ef = srs.calculate(0, 0, 1.3, 0)
        assert.is_true(new_ef >= 1.3)
      end)
    end)

    describe("quality >= 3 (correct answer)", function()
      -- SM-2: repetitions=0 → interval=1
      it("test_srs_reps0_interval1_AC3 — reps=0 correct → interval=1", function()
        local _, new_interval, new_reps = srs.calculate(3, 0, 2.5, 0)
        assert.equals(1, new_interval)
        assert.equals(1, new_reps)
      end)

      -- SM-2: repetitions=1 → interval=6
      it("test_srs_reps1_interval6_AC3 — reps=1 correct → interval=6", function()
        local _, new_interval, new_reps = srs.calculate(4, 1, 2.5, 1)
        assert.equals(6, new_interval)
        assert.equals(2, new_reps)
      end)

      -- SM-2: repetitions>=2 → interval = interval * ease_factor
      it("test_srs_reps2_multiply_ef_AC3 — reps>=2 correct → interval*EF", function()
        local _, new_interval, new_reps = srs.calculate(4, 2, 2.5, 6)
        assert.equals(math.floor(6 * 2.5), new_interval)
        assert.equals(3, new_reps)
      end)

      it("test_srs_increments_reps_AC3 — correct answer increments repetitions", function()
        local _, _, new_reps = srs.calculate(5, 0, 2.5, 0)
        assert.equals(1, new_reps)
      end)
    end)

    describe("ease_factor calculation", function()
      -- SM-2: EF' = EF + (0.1 - (5-q)*(0.08 + (5-q)*0.02))
      it("test_srs_ef_increase_q5_AC3 — quality=5 increases EF", function()
        local new_ef = srs.calculate(5, 1, 2.5, 1)
        assert.is_true(new_ef > 2.5)
      end)

      it("test_srs_ef_decrease_q3_AC3 — quality=3 decreases EF", function()
        local new_ef = srs.calculate(3, 1, 2.5, 1)
        assert.is_true(new_ef < 2.5)
      end)

      it("test_srs_ef_min_1_3_AC3 — EF minimum is 1.3", function()
        local new_ef = srs.calculate(0, 0, 1.3, 0)
        assert.is_true(new_ef >= 1.3)
      end)

      it("test_srs_ef_converge_1_3_BC15 — repeated failures converge EF to 1.3", function()
        local ef = 2.5
        for _ = 1, 20 do
          ef = srs.calculate(0, 0, ef, 0)
        end
        assert.equals(1.3, ef)
      end)

      -- US-008 AC3: quality=5 perfect recall
      it("test_srs_ef_q5_gt_q4_AC3 — quality=5 yields higher EF than quality=4", function()
        local ef5 = srs.calculate(5, 1, 2.5, 1)
        local ef4 = srs.calculate(4, 1, 2.5, 1)
        assert.is_true(ef5 > ef4)
      end)
    end)

    describe("next_review timestamp", function()
      it("test_srs_next_review_future_AC3 — correct answer returns future timestamp", function()
        local _, new_interval, _, next_review = srs.calculate(4, 1, 2.5, 1)
        local now = os.time()
        local expected = now + new_interval * 86400
        assert.is_true(math.abs(next_review - expected) <= 1)
      end)

      it("test_srs_next_review_1day_AC3 — interval=1 returns timestamp 1 day ahead", function()
        local _, _, _, next_review = srs.calculate(3, 0, 2.5, 0)
        local now = os.time()
        local expected = now + 1 * 86400
        assert.is_true(math.abs(next_review - expected) <= 1)
      end)
    end)

    describe("return value structure", function()
      it("test_srs_returns_4_values_AC3 — returns EF, interval, reps, next_review", function()
        local a, b, c, d = srs.calculate(4, 1, 2.5, 1)
        assert.is_number(a)
        assert.is_number(b)
        assert.is_number(c)
        assert.is_number(d)
      end)
    end)
  end)

  -- ============================================================
  -- is_due() — 到期判断
  -- ============================================================
  describe("is_due()", function()
    -- US-008 AC1: next_review ≤ 当前时间
    it("test_is_due_past_AC1 — past next_review returns true", function()
      local past = os.time() - 86400
      assert.is_true(srs.is_due(past))
    end)

    it("test_is_due_now_AC1 — current time returns true", function()
      local now = os.time()
      assert.is_true(srs.is_due(now))
    end)

    it("test_is_due_future_AC1 — future next_review returns false", function()
      local future = os.time() + 86400
      assert.is_false(srs.is_due(future))
    end)
  end)

  -- ============================================================
  -- determine_status() — 状态判断
  -- ============================================================
  describe("determine_status()", function()
    it("test_status_new_AC3 — reps=0, interval=0 → new", function()
      assert.equals("new", srs.determine_status(0, 0))
    end)

    it("test_status_learning_AC3 — reps=0, interval>0 → learning", function()
      assert.equals("learning", srs.determine_status(0, 1))
    end)

    it("test_status_review_reps1_AC3 — reps=1 → review", function()
      assert.equals("review", srs.determine_status(1, 1))
    end)

    it("test_status_review_reps2_AC3 — reps=2 → review", function()
      assert.equals("review", srs.determine_status(2, 6))
    end)

    -- US-008 AC6: 连续正确 3 次 → mastered
    it("test_status_mastered_AC6 — reps>=3 → mastered", function()
      assert.equals("mastered", srs.determine_status(3, 15))
    end)

    it("test_status_mastered_gt3_AC6 — reps>3 → mastered", function()
      assert.equals("mastered", srs.determine_status(5, 30))
    end)

    -- 状态流转: new → learning → review → mastered
    it("test_status_progression_AC6 — full status flow new→learning→review→mastered", function()
      assert.equals("new", srs.determine_status(0, 0))
      assert.equals("learning", srs.determine_status(0, 1))
      assert.equals("review", srs.determine_status(1, 1))
      assert.equals("review", srs.determine_status(2, 6))
      assert.equals("mastered", srs.determine_status(3, 15))
    end)
  end)
end)
