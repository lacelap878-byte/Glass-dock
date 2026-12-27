-- reads shortcuts.txt and fills the note
local last
function Update()
  local f = io.open(SKIN:GetVariable('CURRENTPATH') .. 'shortcuts.txt', 'r')
  if not f then return 0 end
  local all = f:read('*a'); f:close()
  if all == last then return 0 end
  last = all
  local k, w, x = {}, {}, {}
  for line in all:gmatch('[^\r\n]+') do
    local a, b = line:match('^%s*(.-)%s*|%s*(.-)%s*$')
    if a then k[#k + 1] = a; w[#w + 1] = b else x[#x + 1] = line end
  end
  SKIN:Bang('!SetOption', 'Keys', 'Text', table.concat(k, '#CRLF#'))
  SKIN:Bang('!SetOption', 'What', 'Text', table.concat(w, '#CRLF#'))
  SKIN:Bang('!SetOption', 'Extra', 'Text', table.concat(x, '#CRLF#'))
  SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!UpdateMeter', '*'); SKIN:Bang('!Redraw')
  return 1
end
function Place()
  if SKIN:GetVariable('Placed') == '1' then return end
  local x = SKIN:GetVariable('WORKAREAX') + SKIN:GetVariable('WORKAREAWIDTH') - 260 * SKIN:GetVariable('K')
  SKIN:Bang('!Move', x, 268 * SKIN:GetVariable('K'))
  SKIN:Bang('!WriteKeyValue', 'Variables', 'Placed', '1')
end
