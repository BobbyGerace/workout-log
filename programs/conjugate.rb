require 'json'
require_relative 'lib/util'
require_relative 'lib/workout'

VARS_PATH = File.join(File.dirname(__FILE__), "vars.json")

class MaxEffortProtocol
  def initialize(week)
    @week = week
  end

  def to_s
    if @week == "deload"
      "Deload — 2-3 light sets of 5"
    else
      rm = @week.to_i <= 6 ? 3 : 1
      "Work up to #{rm}RM\n2-3 backoff sets @ ~75%"
    end
  end
end

class DynamicEffortProtocol
  def initialize(max, wave, week)
    @max = max
    @wave = wave
    @week = week
  end

  def to_s
    if @week == "deload"
      pct = @wave.first
      weight = Util.ceil5(@max * pct)
      "Deload (#{(pct * 100).round}% CAT)\n#{weight}x5,5,5 { CAT }"
    else
      pct = @wave[(@week.to_i - 1) % @wave.length]
      weight = Util.ceil5(@max * pct)
      "#{(pct * 100).round}% CAT\n#{weight}x5,5,5,5,5 { CAT }"
    end
  end
end

class Conjugate < Workout
  CONFIG = JSON.parse(File.read(VARS_PATH)).dig("conjugate")

  OPPOSITE_TYPE = {
    "squat"    => "deadlift",
    "deadlift" => "squat",
    "bench"    => "press",
    "press"    => "bench",
  }

  DELOAD_TYPE = {
    "upper" => "bench",
    "lower" => "squat",
  }

  VALID_WEEKS = (1..12).map(&:to_s) + ["deload"]

  def initialize(day, week)
    super(day)
    @week = week.to_s
  end

  def day_names
    {
      "me-upper" => "ME Upper",
      "de-lower" => "DE Lower",
      "de-upper" => "DE Upper",
      "me-lower" => "ME Lower",
    }
  end

  def readme
    <<~README
    A 12-week conjugate program built for hypertrophy, general strength, and
    sustainable recovery. Heavy work is rotated weekly to manage overuse, while
    submaximal backoffs, secondary barbell work, and accessories drive most of
    the hypertrophy and progression.

    # Block Structure

    The program runs 12 weeks across a 6-exercise Max Effort (ME) rotation:

      Weeks 1-6:  Work up to a 3RM + 2-3 backoff sets @ ~75% of the top set
      Weeks 7-12: Work up to a 1RM + 2-3 backoff sets @ ~75% of the top set

    Backoff reps are autoregulated (typically ~5-8 reps).

    # Secondary Barbell Movement

    Each ME day is followed by a secondary barbell movement pairing the opposite
    pattern (deadlift after a squat ME, squat after a deadlift ME, overhead
    after a bench ME, bench after an overhead ME).

    # Dynamic Effort (DE) Days

    DE days use straight weight, 5x5 Compensatory Acceleration Training (CAT) on
    Bench Press (upper) and SSB Squat (lower), moving every rep with max intent.
    Intensity waves across two 3-week waves (repeating for weeks 7-12):

      60% -> 65% -> 70% -> 65% -> 70% -> 75%

    Maxes, the DE wave, the ME rotation, and secondary lifts are all configured
    in programs/vars.json.

    # Deloads

    Take a deload week whenever needed by passing "deload" instead of the week
    number. ME days swap the heavy ME lift for light sets of 5 on the paired
    secondary (so you hit both secondary lifts lightly), and DE days drop to
    3x5 at the opening wave percentage.

    # Accessories

    Accessories are run double-progression style and can be swapped via
    exercise_overrides in programs/vars.json.

    # Running
    ```
    gym w new -t <(ruby ./programs/conjugate.rb me-upper 1)
    ```

    README
  end

  def frontmatter
    validate_week!

    lines = [
      "---",
      "name: #{day_names[@day]}",
      "date: #{Time.now.strftime('%A, %B %-d, %Y')}",
      "program: Conjugate",
      "week: #{@week}",
    ]
    lines << "training-max: #{de_max}" if de_day?
    lines << "deload: #{deload? ? 'true' : 'false'}"
    lines << "---"
    lines.join("\n")
  end

  def exercises
    validate_week!

    case @day
    when "me-upper"
      me = me_entry("upper")
      [
        { key: 'me_upper_main',        name: me['name'],                  protocol: MaxEffortProtocol.new(@week) },
        { key: 'me_upper_secondary',   name: secondary_for(me['type']),   protocol: secondary_protocol },
        { key: 'me_upper_secondary_b', name: 'Chin-Up',                   protocol: '3x6-12', superset: true },
        { key: 'me_upper_accessory_a', name: 'Band Push-Up',              protocol: '3x12-20 { band: mini }' },
        { key: 'me_upper_accessory_b', name: 'Dumbbell Curl',             protocol: '3x10-15', superset: true },
      ]
    when "de-lower"
      [
        { key: 'de_lower_main',        name: 'SSB Squat',                 protocol: de_protocol },
        { key: 'de_lower_secondary',   name: 'Romanian Deadlift',         protocol: '3x8-12' },
        { key: 'de_lower_accessory_b', name: 'Single Leg Calf Raise',     protocol: '3x15-20' },
        { key: 'de_lower_accessory_a', name: 'Sissy Squat',               protocol: '3x8-12', superset: true },
      ]
    when "de-upper"
      [
        { key: 'de_upper_main',        name: 'Bench Press',               protocol: de_protocol },
        { key: 'de_upper_main_b',      name: 'Chin-Up',                   protocol: '5x3-5', superset: true },
        { key: 'de_upper_secondary_a', name: 'Dumbbell Overhead Press',   protocol: '3x8-12' },
        { key: 'de_upper_secondary_b', name: 'Inverted Row',              protocol: '3x10-15', superset: true },
        { key: 'de_upper_accessory_a', name: 'Dumbbell Curl',             protocol: '3x10-15' },
        { key: 'de_upper_accessory_b', name: 'Triceps Rope Push-Down',    protocol: '3x10-15', superset: true },
        { key: 'de_upper_accessory_c', name: 'Dumbbell Fly',              protocol: '3x10-15', superset: true },
      ]
    when "me-lower"
      me = me_entry("lower")
      [
        { key: 'me_lower_main',        name: me['name'],                  protocol: MaxEffortProtocol.new(@week) },
        { key: 'me_lower_secondary',   name: secondary_for(me['type']),   protocol: secondary_protocol },
        { key: 'me_lower_accessory_a', name: 'Single Leg Calf Raise',     protocol: '3x15-20' },
        { key: 'me_lower_accessory_b', name: 'Walking Lunge',             protocol: '3x18-24', superset: true },
      ]
    end
  end

  private

  def exercise_overrides
    CONFIG.fetch('exercise_overrides', {})
  end

  def validate_week!
    raise "Invalid week: expected 1-12 or 'deload'" unless VALID_WEEKS.include?(@week)
  end

  def deload?
    @week == "deload"
  end

  def de_day?
    @day == "de-upper" || @day == "de-lower"
  end

  def de_max
    case @day
    when "de-upper" then CONFIG.dig('maxes', 'bench')
    when "de-lower" then CONFIG.dig('maxes', 'ssb_squat')
    end
  end

  def de_protocol
    DynamicEffortProtocol.new(de_max, CONFIG.fetch('de_wave'), @week)
  end

  def me_entry(slot)
    if deload?
      type = DELOAD_TYPE.fetch(slot)
      { "name" => CONFIG.dig('secondaries', type), "type" => type }
    else
      rotation = CONFIG.dig('me_rotation', slot)
      rotation[(@week.to_i - 1) % rotation.length]
    end
  end

  def secondary_for(me_type)
    opposite = OPPOSITE_TYPE.fetch(me_type)
    CONFIG.dig('secondaries', opposite)
  end

  def secondary_protocol
    deload? ? '2x5-8' : '3x5-8'
  end
end

day = ARGV[0]
week = ARGV[1]

puts Conjugate.new(day, week).to_s
