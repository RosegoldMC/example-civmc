require "rosegold-civmc"

# START is the walkway cell west of the first row, with y at the bot's feet
# (one above the glass pane). Rows run east (+x), SPACING blocks apart to the
# south (+z). The first tree grows from dirt SPACING blocks east of START.
# Set FAR_WALKWAY to the distance east from START to the other end walkway.
# Run after the trees grow. Later empty or ungrown cells go through the same
# cut and replant cycle. Set TRUNK_HEIGHT to the tallest trunk; extra cuts on
# shorter trees break leaves. Use straight trunks and clear fancy oak branches
# and leaves hanging into the walkway at head height by hand.
# When restarted, the bot picks up its own progress from where it stands.
# Read the current CivMC rules and try this on a test server first:
# https://github.com/RosegoldMC/civmc.cr/blob/main/guide/bot-legality.md
START        = {0, 64, 0}
ROWS         =  3
TREES        =  5
SPACING      =  4
TRUNK_HEIGHT =  5
FAR_WALKWAY  = 24
AXE          = "iron_axe"
LOG          = "oak_log"
SAPLING      = "oak_sapling"

def cut(bot, x, y, z, face)
  cue = bot.dig_until_wear(Rosegold::Vec3i.new(x, y, z), face, block_name: LOG, late_ticks: 4)
  raise "dig at #{x} #{y} #{z} ended with #{cue}" unless cue.worn? || cue.unconfirmed?
end

def go(bot, x, z)
  row = bot.z.floor.to_i
  bot.move_to(bot.x, row + 0.5) if (bot.z - row - 0.5).abs > 0.1
  [row, z].uniq.each { |cz| bot.move_to_cell(x, cz) || raise "stuck walking to #{x} #{cz}" }
end

bot = Rosegold::CivMC::Bot.new(ENV["SERVER_ADDRESS"]? || Rosegold::CivMC::DEFAULT_ADDRESS)
begin
  bot.join_game

  west, walk_y, start_z = START
  east = west + FAR_WALKWAY
  x, z = bot.x.floor.to_i, bot.z.floor.to_i
  on_end = x == west || x == east
  row = (0...ROWS).find { |i| start_z + i * SPACING >= z }
  on_row = row && west < x && x < east && z == start_z + row * SPACING
  unless row && bot.y.floor == walk_y && z >= start_z && (on_end || on_row)
    raise "not on a farm walkway at #{bot.x} #{bot.y} #{bot.z}"
  end
  if on_end && row.even? != (x == west)
    raise "off the snake path" unless z == start_z + row * SPACING
    row += 1
  end

  first = true
  unconfirmed = [] of Tuple(Int32, Int32)
  (row...ROWS).each do |i|
    z = start_z + i * SPACING
    dir = i.even? ? 1 : -1
    face = dir > 0 ? BlockFace::West : BlockFace::East
    go(bot, x, z)
    trees = (1..TREES).map { |t| west + t * SPACING }
    (dir > 0 ? trees : trees.reverse).each do |tx|
      next if (tx - x) * dir < 0
      bot.inventory.pick!(AXE)
      unless tx == x # started inside this trunk
        go(bot, tx - dir, z)
        if first # the feet log may already be gone; aiming at a missing log hits the ground below
          cut(bot, tx, walk_y + 1, z, face)
          cut(bot, tx, walk_y, z, face) unless bot.move_to_cell(tx, z, stuck_timeout_ticks: 10)
        else
          cut(bot, tx, walk_y, z, face)
          cut(bot, tx, walk_y + 1, z, face)
        end
        bot.move_to_cell(tx, z) || raise "stuck entering trunk at #{tx} #{z}"
      end
      (walk_y + 2...walk_y + TRUNK_HEIGHT).each { |y| cut(bot, tx, y, z, BlockFace::Bottom) }
      go(bot, tx - dir, z)
      bot.inventory.pick!(SAPLING)
      bot.wait_tick
      cue = bot.place_until_used(Rosegold::Vec3i.new(tx, walk_y - 1, z), BlockFace::Top)
      raise "planting at #{tx} #{z} ended with #{cue}" unless cue.used? || cue.unconfirmed?
      unconfirmed << {tx, z} if cue.unconfirmed?
      first = false
    end
    x = dir > 0 ? east : west
  end
  puts unconfirmed.empty? ? "Tree farm done" : "Tree farm done; check saplings at #{unconfirmed.join(", ")}"
ensure
  bot.stop_digging
  bot.disconnect("Example complete")
end
