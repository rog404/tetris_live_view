defmodule TetrisWeb.TetrisView do
  use TetrisWeb, :live_view

  @column 10
  @row 20
  @reset_color "bg-gray-400"
  @locked_color "bg-gray-600"
  @yellow "bg-amber-400"
  @red "bg-rose-400"
  @blue "bg-sky-400"
  @green "bg-emerald-400"
  @orange "bg-orange-400"
  @purple "bg-purple-400"

  @tetrominos %{
    t: {[3, 4, 5, 14], @purple},
    l: {[4, 5, 14, 24], @orange},
    j: {[3, 4, 14, 24], @blue},
    o: {[4, 5, 14, 15], @yellow},
    z: {[3, 4, 14, 15], @red},
    s: {[4, 5, 13, 14], @green},
    i: {[3, 4, 5, 6], @blue}
  }

  # Rotation patterns for each tetromino (relative to first block)
  @rotation_patterns %{
    t: [[0, 1, 2, 11], [0, 10, 11, 20], [0, 9, 10, 11], [0, 1, 10, 11]],
    l: [[0, 1, 10, 20], [0, 1, 2, 10], [0, 10, 19, 20], [0, 10, 11, 12]],
    j: [[0, 1, 11, 21], [0, 1, 2, 12], [0, 1, 10, 11], [0, 10, 11, 12]],
    o: [[0, 1, 10, 11]],
    z: [[0, 1, 11, 12], [0, 9, 10, 19], [0, 1, 11, 12], [0, 9, 10, 19]],
    s: [[0, 1, 9, 10], [0, 10, 11, 21], [0, 1, 9, 10], [0, 10, 11, 21]],
    i: [[0, 1, 2, 3], [0, 10, 20, 30], [0, 1, 2, 3], [0, 10, 20, 30]]
  }

  def mount(_params, _session, socket) do
    socket
    |> assign(:game_active, false)
    |> assign(:score, 0)
    |> assign(:game_over, false)
    |> assign(:timer_ref, nil)
    |> handle_initial_values()
    |> handle_initial_cells()
    |> handle_init_tetromino()
    |> then(&{:ok, &1})
  end

  def render(assigns) do
    ~H"""
    <div class="flex flex-col items-center p-8">
      <h1 class="text-4xl font-bold mb-4">Tetris LiveView</h1>

      <div class="mb-4 text-xl">
        <span class="font-semibold">Score:</span>
        <span class="ml-2"><%= @score %></span>
      </div>

      <%= if @game_over do %>
        <div class="mb-4 text-2xl text-red-600 font-bold">
          Game Over!
        </div>
      <% end %>

      <div class="flex justify-center gap-8" phx-window-keydown="keydown">
        <div class="grid grid-cols-10 gap-0.5 border-4 border-gray-800 rounded-sm bg-gray-900 p-1">
          <div
            :for={cell <- @cells}
            class={"rounded-sm #{cell.color} h-8 w-8 transition-colors duration-100"}
            data-index={cell.index}
          />
        </div>

        <div class="flex flex-col gap-3">
          <button
            class="outline bg-green-600 h-10 rounded-sm px-4 text-white hover:bg-green-700 disabled:bg-gray-400 disabled:cursor-not-allowed"
            phx-click="start_game"
            disabled={@game_active}
          >
            <%= if @game_active, do: "Playing...", else: "Start Game" %>
          </button>

          <button
            class="outline bg-purple-500 h-10 rounded-sm px-4 text-white hover:bg-purple-700 disabled:bg-gray-400 disabled:cursor-not-allowed"
            phx-click="rotate"
            disabled={!@game_active or @game_over}
          >
            Rotate (K)
          </button>

          <button
            class="outline bg-slate-500 h-10 rounded-sm px-4 text-white hover:bg-slate-700"
            phx-click="reset"
          >
            Reset
          </button>

          <div class="mt-4 p-3 bg-gray-100 rounded text-sm">
            <div class="font-semibold mb-2">Controls:</div>
            <div>H - Move Left</div>
            <div>L - Move Right</div>
            <div>J - Move Down</div>
            <div>K - Rotate</div>
            <div>Space - Drop</div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp handle_initial_values(socket) do
    socket
    |> assign(:column, @column)
    |> assign(:row, @row)
    |> assign(:cell_count, @column * @row)
  end

  defp handle_initial_cells(socket) do
    cells =
      0..(@column * @row - 1)
      |> Enum.map(fn index ->
        %{color: @reset_color, index: index, locked: false}
      end)

    assign(socket, :cells, cells)
  end

  defp handle_init_tetromino(socket) do
    tetromino = %{
      coordinates: [],
      color: @reset_color,
      type: nil,
      rotation_index: 0,
      anchor: nil
    }

    assign(socket, :tetromino, tetromino)
  end

  # Timer tick - move piece down automatically
  def handle_info(:tick, socket) do
    if socket.assigns.game_over do
      {:noreply, socket}
    else
      socket
      |> try_move_down()
      |> then(&{:noreply, &1})
    end
  end

  # Start the game
  def handle_event("start_game", _params, socket) do
    # Cancel existing timer if any
    if socket.assigns.timer_ref do
      Process.cancel_timer(socket.assigns.timer_ref)
    end

    # Start new game
    timer_ref = Process.send_after(self(), :tick, 800)

    socket
    |> assign(:game_active, true)
    |> assign(:timer_ref, timer_ref)
    |> spawn_new_tetromino()
    |> then(&{:noreply, &1})
  end

  # Keyboard controls
  def handle_event("keydown", %{"key" => "h"}, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, try_move_horizontal(socket, -1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", %{"key" => "l"}, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, try_move_horizontal(socket, 1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", %{"key" => "j"}, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, try_move_down(socket)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", %{"key" => "k"}, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, try_rotate(socket)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", %{"key" => " "}, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, hard_drop(socket)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", _params, socket), do: {:noreply, socket}

  # Button events
  def handle_event("rotate", _params, socket) do
    if socket.assigns.game_active and not socket.assigns.game_over do
      {:noreply, try_rotate(socket)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("reset", _params, socket) do
    # Cancel timer if exists
    if socket.assigns.timer_ref do
      Process.cancel_timer(socket.assigns.timer_ref)
    end

    socket
    |> assign(:game_active, false)
    |> assign(:game_over, false)
    |> assign(:score, 0)
    |> assign(:timer_ref, nil)
    |> handle_initial_cells()
    |> handle_init_tetromino()
    |> then(&{:noreply, &1})
  end

  # Spawn a new tetromino
  defp spawn_new_tetromino(socket) do
    {type, {initial_coords, color}} = Enum.random(@tetrominos)

    tetromino = %{
      coordinates: initial_coords,
      color: color,
      type: type,
      rotation_index: 0,
      anchor: 3
    }

    socket = assign(socket, :tetromino, tetromino)

    # Check if we can spawn (game over check)
    if can_place?(socket, initial_coords) do
      render_current_piece(socket)
    else
      socket
      |> assign(:game_over, true)
      |> assign(:game_active, false)
    end
  end

  # Try to move piece down
  defp try_move_down(socket) do
    %{tetromino: tetromino} = socket.assigns
    new_coords = Enum.map(tetromino.coordinates, &(&1 + @column))

    if can_place?(socket, new_coords) do
      # Move down successful
      socket
      |> update(:tetromino, fn t -> %{t | coordinates: new_coords, anchor: t.anchor + @column} end)
      |> render_current_piece()
      |> schedule_next_tick()
    else
      # Can't move down - lock the piece
      socket
      |> lock_piece()
      |> clear_lines()
      |> spawn_new_tetromino()
    end
  end

  # Try to move piece horizontally
  defp try_move_horizontal(socket, direction) do
    %{tetromino: tetromino} = socket.assigns
    new_coords = Enum.map(tetromino.coordinates, &(&1 + direction))

    # Check wall collision
    if wall_collision?(tetromino.coordinates, direction) do
      socket
    else
      if can_place?(socket, new_coords) do
        socket
        |> update(:tetromino, fn t -> %{t | coordinates: new_coords, anchor: t.anchor + direction} end)
        |> render_current_piece()
      else
        socket
      end
    end
  end

  # Hard drop - drop piece to the bottom immediately
  defp hard_drop(socket) do
    %{tetromino: tetromino} = socket.assigns

    drop_distance =
      Enum.reduce_while(1..@row, 0, fn distance, _acc ->
        new_coords = Enum.map(tetromino.coordinates, &(&1 + distance * @column))
        if can_place?(socket, new_coords) do
          {:cont, distance}
        else
          {:halt, distance - 1}
        end
      end)

    if drop_distance > 0 do
      new_coords = Enum.map(tetromino.coordinates, &(&1 + drop_distance * @column))

      socket
      |> update(:tetromino, fn t -> %{t | coordinates: new_coords, anchor: t.anchor + drop_distance * @column} end)
      |> render_current_piece()
      |> lock_piece()
      |> clear_lines()
      |> spawn_new_tetromino()
    else
      socket
      |> lock_piece()
      |> clear_lines()
      |> spawn_new_tetromino()
    end
  end

  # Try to rotate piece
  defp try_rotate(socket) do
    %{tetromino: tetromino} = socket.assigns
    rotation_states = @rotation_patterns[tetromino.type]

    # Get next rotation state
    next_rotation_index = rem(tetromino.rotation_index + 1, length(rotation_states))
    relative_coords = Enum.at(rotation_states, next_rotation_index)

    # Calculate absolute coordinates based on anchor
    new_coords = Enum.map(relative_coords, &(&1 + tetromino.anchor))

    # Try to place at new rotation
    if can_place?(socket, new_coords) do
      socket
      |> update(:tetromino, fn t ->
        %{t | coordinates: new_coords, rotation_index: next_rotation_index}
      end)
      |> render_current_piece()
    else
      # Try wall kicks (shift left or right if rotation would hit wall)
      try_wall_kick(socket, new_coords, next_rotation_index)
    end
  end

  # Try wall kick when rotation fails
  defp try_wall_kick(socket, new_coords, next_rotation_index) do
    %{tetromino: tetromino} = socket.assigns

    # Try kicking right or left
    kicks = [1, -1, 2, -2]

    Enum.find_value(kicks, socket, fn kick ->
      kicked_coords = Enum.map(new_coords, &(&1 + kick))

      if can_place?(socket, kicked_coords) and not wall_collision?(new_coords, kick) do
        socket
        |> update(:tetromino, fn t ->
          %{t | coordinates: kicked_coords, rotation_index: next_rotation_index, anchor: t.anchor + kick}
        end)
        |> render_current_piece()
      else
        false
      end
    end) || socket
  end

  # Check if piece can be placed at given coordinates
  defp can_place?(socket, coordinates) do
    Enum.all?(coordinates, fn coord ->
      # Check bounds
      coord >= 0 and coord < socket.assigns.cell_count and
      # Check if cell is not locked
      not Enum.at(socket.assigns.cells, coord).locked
    end)
  end

  # Check wall collision for horizontal movement
  defp wall_collision?(coordinates, direction) do
    Enum.any?(coordinates, fn coord ->
      col = rem(coord, @column)
      (direction < 0 and col == 0) or (direction > 0 and col == @column - 1)
    end)
  end

  # Lock current piece in place
  defp lock_piece(socket) do
    %{tetromino: tetromino} = socket.assigns

    socket
    |> update(:cells, fn cells ->
      Enum.map(cells, fn cell ->
        if cell.index in tetromino.coordinates do
          %{cell | locked: true, color: tetromino.color}
        else
          cell
        end
      end)
    end)
  end

  # Clear completed lines
  defp clear_lines(socket) do
    # Group cells by row
    rows = Enum.group_by(socket.assigns.cells, fn cell -> div(cell.index, @column) end)

    # Find completed rows
    completed_rows =
      Enum.filter(rows, fn {_row_num, cells} ->
        length(cells) == @column and Enum.all?(cells, & &1.locked)
      end)
      |> Enum.map(fn {row_num, _cells} -> row_num end)
      |> Enum.sort()

    if length(completed_rows) > 0 do
      socket
      |> remove_completed_rows(completed_rows)
      |> update(:score, &(&1 + calculate_score(length(completed_rows))))
    else
      socket
    end
  end

  # Remove completed rows and shift down
  defp remove_completed_rows(socket, completed_rows) do
    cells = socket.assigns.cells

    # Remove completed rows and shift everything down
    new_cells =
      cells
      |> Enum.reject(fn cell -> div(cell.index, @column) in completed_rows end)
      |> Enum.map(fn cell ->
        row = div(cell.index, @column)
        rows_below = Enum.count(completed_rows, &(&1 > row))
        new_index = cell.index + rows_below * @column
        %{cell | index: new_index}
      end)

    # Add new empty rows at top
    empty_cells =
      0..(length(completed_rows) * @column - 1)
      |> Enum.map(fn index ->
        %{color: @reset_color, index: index, locked: false}
      end)

    assign(socket, :cells, empty_cells ++ new_cells)
  end

  # Calculate score based on lines cleared
  defp calculate_score(lines_cleared) do
    case lines_cleared do
      1 -> 100
      2 -> 300
      3 -> 500
      4 -> 800
      _ -> 0
    end
  end

  # Render current piece on the board
  defp render_current_piece(socket) do
    %{tetromino: tetromino, cells: cells} = socket.assigns

    new_cells =
      Enum.map(cells, fn cell ->
        if cell.locked do
          cell
        else
          if cell.index in tetromino.coordinates do
            %{cell | color: tetromino.color}
          else
            %{cell | color: @reset_color}
          end
        end
      end)

    assign(socket, :cells, new_cells)
  end

  # Schedule next tick
  defp schedule_next_tick(socket) do
    if socket.assigns.timer_ref do
      Process.cancel_timer(socket.assigns.timer_ref)
    end

    timer_ref = Process.send_after(self(), :tick, 800)
    assign(socket, :timer_ref, timer_ref)
  end
end
