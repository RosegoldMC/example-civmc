require "rosegold-civmc"

# Configure these for your farm before running.
# START is the entry walkway cell beside the first row: the glass pane the bot
# stands on, with y at the bot's feet (one above the pane). Rows run +x from it,
# each SPACING blocks south (+z) of the last, and a second walkway joins the far
# ends FAR_WALKWAY blocks east. Each trunk grows from dirt set into its row,
# the first tree SPACING blocks east of START.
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

  # Start anywhere on a walkway, including after a disconnect. The bot works in
  # snake order and assumes everything before its position is already done.
  west, walk_y, start_z = START
  east = west + FAR_WALKWAY
  x, z = bot.x.floor.to_i, bot.z.floor.to_i
  on_end = x == west || x == east
  row = (0...ROWS).find { |i| on_end ? start_z + i * SPACING >= z && i.even? == (x == west) : start_z + i * SPACING == z }
  raise "not on a farm walkway at #{bot.x} #{bot.z}" unless on_end || (row && (west..east).includes?(x))

  first = true
  ((row || ROWS)...ROWS).each do |i|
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
      first = false
    end
    x = dir > 0 ? east : west
  end
  puts "Tree farm done"
ensure
  bot.stop_digging
  bot.disconnect("Example complete")
end
