-- Class Notifier: plugin for "HD Image/Video Player V2".
--   As overlay: covers the screen with a notice around each period start.
--   As slot:    shows upcoming assessments, one page per level.
-- All data comes from schedule.json, which is written by ./service.
local api = ...

local M = {}

local regular = resource.load_font(api.localized "regular.ttf")
local bold = resource.load_font(api.localized "bold.ttf")

local function grey(v)
    return resource.create_colored_texture(v, v, v, 1)
end

local BLACK, LINE, CARD, CARD_TOP = grey(0), grey(1), grey(0.10), grey(0.17)

local WHITE, SOFT, DIM = {1, 1, 1}, {0.75, 0.75, 0.75}, {0.28, 0.28, 0.28}

local PAGE_SECONDS = 12 -- minimum reading time per assessment page

local config = {department = "", school = "", footer = ""}
local materials = resource.load_image{file = api.localized "materials.png"}
local schedule = {notices = {}, assessments = {}, offset = 0}
local revision = 0 -- increases with new data, invalidates layouts

-- Clock ---------------------------------------------------------------
-- api.wall_time() of the player only counts from boot, so use the system
-- clock. Sample it rarely and let sys.now() advance it in between.

local clock_diff, clock_sampled
local function unix_now()
    local now = sys.now()
    if not clock_sampled or now - clock_sampled > 5 then
        clock_diff = os.time() - now
        clock_sampled = now
    end
    return now + clock_diff + (schedule.offset or 0)
end

-- Text helpers --------------------------------------------------------

local function write(font, x, y, text, size, ink, alpha)
    return font:write(x, y, text, size, ink[1], ink[2], ink[3], alpha or 1)
end

local function write_center(font, x1, x2, y, text, size, ink, alpha)
    local w = font:width(text, size)
    write(font, x1 + (x2 - x1 - w) / 2, y, text, size, ink, alpha)
end

local function write_right(font, x2, y, text, size, ink, alpha)
    write(font, x2 - font:width(text, size), y, text, size, ink, alpha)
end

-- Largest size up to 'size' at which text fits into max_w
local function fit(font, text, size, max_w)
    local w = font:width(text, size)
    if w > max_w then
        size = math.floor(size * max_w / w)
    end
    return size
end

local function wrap(font, text, size, max_w)
    local lines = {}
    for paragraph in (text .. "\n"):gmatch("(.-)\r?\n") do
        local line
        for word in paragraph:gmatch("%S+") do
            local longer = line and (line .. " " .. word) or word
            if line and font:width(longer, size) > max_w then
                lines[#lines+1] = line
                line = word
            else
                line = longer
            end
        end
        if line then
            lines[#lines+1] = line
        end
    end
    return lines
end

-- Both screens are designed for 1920x1080 and drawn scaled --------------

local function scaled(target, draw)
    local w, h = target.x2 - target.x1, target.y2 - target.y1
    gl.pushMatrix()
    gl.translate(target.x1, target.y1)
    gl.scale(w / 1920, h / 1080)
    draw()
    gl.popMatrix()
end

local function draw_brand(alpha)
    local school = config.school ~= "" and (" | " .. config.school) or ""
    write_right(regular, 1898, 14, school, 48, DIM, alpha)
    write_right(bold, 1898 - regular:width(school, 48), 14, config.department, 48, WHITE, alpha)
end

local function draw_footer(text, alpha)
    if schedule.demo then
        text = "DEMO DATA: add your Google Sheet link in the setup"
    end
    write_right(regular, 1886, 1016, text, 48, schedule.demo and WHITE or DIM, alpha)
end

-- Class notice ----------------------------------------------------------

local function active_notice(now)
    for _, notice in ipairs(schedule.notices) do
        if now >= notice.show and now < notice.hide then
            return notice
        end
    end
end

local GRID = {{1,1}, {2,1}, {3,1}, {2,2}, {3,2}, {3,2}, {4,2}, {4,2}, {3,3}}

-- The note takes one to three lines at the bottom of the screen
local NOTE_BOTTOM = 1050

local function layout_note(text)
    local size = 60
    local lines = wrap(bold, text, size, 1800)
    while #lines > 2 and size > 40 do
        size = size - 2
        lines = wrap(bold, text, size, 1800)
    end
    while #lines > 3 do
        lines[#lines] = nil
    end
    -- Narrow the text while it needs no extra line, so lines get similar lengths
    for width = 1750, 600, -50 do
        local narrower = wrap(bold, text, size, width)
        if #narrower > #lines then
            break
        end
        lines = narrower
    end
    local step = size * 1.15
    return {lines = lines, size = size, step = step, y = NOTE_BOTTOM - #lines * step}
end

local function layout_notice(notice)
    local note = layout_note(config.note or "")
    local n = #notice.classes
    local cols, rows
    if GRID[n] then
        cols, rows = GRID[n][1], GRID[n][2]
    else
        cols = 4
        rows = math.ceil(n / cols)
    end
    local x1, y1, x2, y2, gap = 60, 300, 1860, 1020, 30
    if #note.lines > 0 then
        y2 = note.y - 35
    end
    local w = (x2 - x1 - gap * (cols - 1)) / cols
    local h = (y2 - y1 - gap * (rows - 1)) / rows
    -- Same text sizes on all cards: the longest name decides
    local unit = math.min(h, 440)
    local name_size, room_size = math.floor(unit * 0.34), math.floor(unit * 0.28)
    local teacher_size = math.floor(math.max(30, unit * 0.12))
    for _, class in ipairs(notice.classes) do
        name_size = fit(bold, class.name, name_size, w - 50)
        room_size = fit(bold, class.room, room_size, w - 50)
        teacher_size = fit(regular, class.teacher, teacher_size, w - 50)
    end
    local cards = {}
    for i, class in ipairs(notice.classes) do
        local row = math.floor((i - 1) / cols)
        local in_row = math.min(cols, n - row * cols)
        -- center a last row that isn't full
        local shift = (cols - in_row) * (w + gap) / 2
        local x = x1 + ((i - 1) % cols) * (w + gap) + shift
        cards[i] = {
            x1 = x, x2 = x + w, y = y1 + row * (h + gap), class = class,
        }
    end
    return {
        note = note, cards = cards, h = h, strip = math.floor(h * 0.50),
        name = name_size, room = room_size, teacher = teacher_size,
    }
end

local notice_layout, notice_key

local function draw_notice(notice, now)
    local key = notice.id .. "/" .. revision
    if key ~= notice_key then
        notice_layout, notice_key = layout_notice(notice), key
    end
    local l = notice_layout

    BLACK:draw(0, 0, 1920, 1080)
    draw_brand(1)

    local title = notice.day .. "  Period " .. notice.period
    write(regular, 60, 120, title, 120, WHITE)
    local left = notice.starts - now
    local status, big
    if left > 0 then
        local seconds = math.ceil(left)
        status = "Starts in"
        big = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
        write(regular, 60 + regular:width(title, 120) + 40, 168, notice.time, 56, SOFT)
    else
        status = notice.time
        big = "Now"
    end
    write_right(bold, 1860, 120, big, 120, WHITE)
    write_right(regular, 1860 - bold:width(big, 120) - 30, 168, status, 56, SOFT)

    for _, card in ipairs(l.cards) do
        local y, split = card.y, card.y + l.strip
        CARD_TOP:draw(card.x1, y, card.x2, split)
        CARD:draw(card.x1, split, card.x2, y + l.h)
        write_center(bold, card.x1, card.x2, y + (l.strip - l.name) / 2, card.class.name, l.name, WHITE)
        local rest = l.h - l.strip
        local top = split + (rest - l.room - l.teacher * 1.15) / 2
        write_center(bold, card.x1, card.x2, top, card.class.room, l.room, WHITE)
        write_center(regular, card.x1, card.x2, top + l.room + l.teacher * 0.15, card.class.teacher, l.teacher, SOFT)
    end
    for i, line in ipairs(l.note.lines) do
        write_center(bold, 0, 1920, l.note.y + (i - 1) * l.note.step, line, l.note.size, WHITE)
    end
    if schedule.demo then
        write(regular, 60, 20, "DEMO DATA: no Google Sheet link yet", 40, WHITE)
    end
end

-- Assessments -----------------------------------------------------------
-- One row per assessment: level and name | syllabus | dates per class

local TOP, BOTTOM = 180, 1000
local NAME_X, NAME_W = 60, 270
local SYLLABUS_X = 350
local DATES_W = 560

local function measure(item, size, right, max_h)
    local lines = wrap(regular, item.syllabus, size, right - DATES_W - 40 - SYLLABUS_X)
    local title_size = size * 1.25
    local title = wrap(regular, item.title, title_size, NAME_W)
    local step, pad = size * 1.22, size * 0.5
    while #lines * step + pad * 2 > max_h do
        lines[#lines] = nil
        lines[#lines] = lines[#lines] .. " ..."
    end
    return {
        item = item, lines = lines, title = title, size = size, pad = pad,
        step = step, title_size = title_size,
        h = pad * 2 + math.max(
            size * 2.1 + #title * title_size * 1.1,
            #lines * step,
            #item.dates * step
        ),
    }
end

local function paginate(items, size, right)
    local pages, page, used = {}, {}, 0
    for _, item in ipairs(items) do
        local row = measure(item, size, right, BOTTOM - TOP)
        if #page > 0 and used + row.h > BOTTOM - TOP then
            pages[#pages+1] = page
            page, used = {}, 0
        end
        page[#page+1] = row
        used = used + row.h
    end
    if #page > 0 then
        pages[#pages+1] = page
    end
    return pages
end

-- filter: "" for all levels, or a list such as "7TH,8TH"
local function assessment_pages(filter, right)
    local wanted = {}
    for key in filter:gmatch("[^,]+") do
        wanted[key] = true
    end
    local items = {}
    for _, item in ipairs(schedule.assessments) do
        if filter == "" or wanted[item.key] then
            items[#items+1] = item
        end
    end
    -- Fewest pages wins, then the largest text
    local best
    for _, size in ipairs{42, 38, 34} do
        local pages = paginate(items, size, right)
        if not best or #pages < #best then
            best = pages
        end
    end
    return best
end

local function draw_assessments(pages, current, right, alpha)
    BLACK:draw(0, 0, 1920, 1080, alpha)
    draw_brand(alpha)
    write(regular, 60, 72, "Upcoming assessments", 84, WHITE, alpha)
    draw_footer(config.footer or "", alpha)

    local page = pages[current]
    if not page then
        local text, detail = "No upcoming assessments", ""
        if schedule.error and schedule.error ~= "" then
            text, detail = "Cannot load the Google Sheet", schedule.error
        end
        write_center(regular, 0, 1920, 480, text, 72, WHITE, alpha)
        write_center(regular, 0, 1920, 590, detail, fit(regular, detail, 40, 1800), SOFT, alpha)
        return
    end
    if #pages > 1 then
        write(regular, 60, 1016, string.format("%d / %d", current, #pages), 48, DIM, alpha)
    end
    if config.materials ~= false then
        local state, w, h = materials:state()
        if state == "loaded" then
            materials:draw(1735, 195, 1735 + w, 195 + h, alpha)
        end
    end

    local y, dates_x = TOP, right - DATES_W
    for _, row in ipairs(page) do
        local size, top = row.size, y + row.pad
        LINE:draw(60, y, right, y + 4, alpha)
        write(regular, NAME_X, top, row.item.level, size * 2, WHITE, alpha)
        for i, line in ipairs(row.title) do
            write(regular, NAME_X, top + size * 2.1 + (i - 1) * row.title_size * 1.1,
                line, fit(regular, line, row.title_size, NAME_W), SOFT, alpha)
        end
        for i, line in ipairs(row.lines) do
            write(regular, SYLLABUS_X, top + (i - 1) * row.step, line, size, WHITE, alpha)
        end
        for i, group in ipairs(row.item.dates) do
            local dy = top + (i - 1) * row.step
            local font = group.soon and bold or regular
            local due_w = font:width(group.due, size)
            write(font, right - due_w, dy, group.due, size, group.soon and WHITE or SOFT, alpha)
            -- undated text may use the whole line
            local date_w = group.due == "" and DATES_W - size * 5 or size * 5.5
            write(font, dates_x, dy, group.date, fit(font, group.date, size, date_w - 15), WHITE, alpha)
            local class_x = dates_x + date_w
            local class_size = fit(regular, group.classes, size, right - due_w - 20 - class_x)
            write(regular, class_x, dy + (size - class_size) * 0.8, group.classes, class_size, WHITE, alpha)
        end
        y = y + row.h
    end
end

-- Interface to the player -------------------------------------------------

local function mode_of(ctx)
    local mode = ctx.child_config and ctx.child_config.mode or "auto"
    if mode == "auto" then
        mode = ctx.is_primary and "assessments" or "notice"
    end
    return mode
end

function M.updated_config_json(new_config)
    config = new_config
    revision = revision + 1
end

function M.updated_schedule_json(new_schedule)
    schedule = new_schedule
    revision = revision + 1
end

function M.unload()
    materials:dispose()
end

function M.merge_info(ctx)
    return {
        mode = mode_of(ctx),
        level = ctx.child_config and ctx.child_config.level or "",
    }
end

function M.init(ctx)
    if mode_of(ctx) == "notice" then
        return {
            draw = function(canvas, target)
                local now = unix_now()
                local notice = active_notice(now)
                if notice then
                    scaled(target, function()
                        draw_notice(notice, now)
                    end)
                end
            end
        }
    end

    local filter = ctx.child_config and ctx.child_config.level or ""
    local pages, pages_revision, right
    return {
        draw = function(canvas, target)
            if pages_revision ~= revision then
                right = config.materials ~= false and 1690 or 1860
                pages, pages_revision = assessment_pages(filter, right), revision
            end
            local current = 1
            if #pages > 0 then
                -- Show as many pages as fit into this slot. The next
                -- round of the playlist continues where this one ends.
                local per_slot = math.max(1, math.min(#pages, math.floor(ctx.duration / PAGE_SECONDS)))
                local step = math.min(per_slot - 1, math.floor(ctx.progress * per_slot))
                current = ((ctx.cnt or 0) * per_slot + step) % #pages + 1
            end
            scaled(target, function()
                draw_assessments(pages, current, right, ctx.reveal)
            end)
        end
    }
end

return M
