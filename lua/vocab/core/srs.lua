-- vocab.core.srs — SM-2 Spaced Repetition Algorithm
-- Pure functions for calculating review intervals, ease factors, and status

local M = {}

--- SM-2 algorithm: calculate next review parameters
--- @param quality number User rating (0-5)
--- @param repetitions number Consecutive correct count
--- @param ease_factor number Current ease factor (>= 1.3)
--- @param interval number Current interval in days
--- @return number new_ease_factor
--- @return number new_interval
--- @return number new_repetitions
--- @return number next_review_timestamp (Unix time)
function M.calculate(quality, repetitions, ease_factor, interval)
  local new_ef = ease_factor
  local new_interval = interval
  local new_reps = repetitions

  if quality < 3 then
    -- Incorrect answer: reset
    new_reps = 0
    new_interval = 1
  else
    -- Correct answer
    new_reps = repetitions + 1
    if repetitions == 0 then
      new_interval = 1
    elseif repetitions == 1 then
      new_interval = 6
    else
      new_interval = math.floor(interval * ease_factor)
    end
  end

  -- Update ease factor (applies regardless of correctness)
  new_ef = ease_factor + 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02)
  if new_ef < 1.3 then
    new_ef = 1.3
  end

  local next_review = os.time() + new_interval * 86400

  return new_ef, new_interval, new_reps, next_review
end

--- Check if a word is due for review
--- @param next_review number Unix timestamp of next review
--- @return boolean is_due
function M.is_due(next_review)
  return os.time() >= next_review
end

--- Determine word status based on repetitions and interval
--- @param repetitions number Consecutive correct count
--- @param interval number Current interval in days
--- @return string status "new"|"learning"|"review"|"mastered"
function M.determine_status(repetitions, interval)
  if repetitions == 0 and interval == 0 then
    return "new"
  elseif repetitions == 0 and interval > 0 then
    return "learning"
  elseif repetitions >= 3 then
    return "mastered"
  else
    return "review"
  end
end

return M
