-- Server: pm_phone delivery
local sv = assert(io.open('resource/sv_main.lua', 'r')):read('*a'):gsub('\r', '')
local a = assert(sv:find('local function sendPmPhoneAnnouncement', 1, true))
local b = assert(sv:find('-- Adding all known events', a, true))
local calls = {}
local env = setmetatable({
    GetPlayers = function() return { '1', '2', '3' } end,
    exports = { pm_phone = { Notify = function(_, id, data)
        calls[id] = data
        if id == 2 then return false, 'nophone' end
        if id == 3 then error('boom') end
        return true, 'id'
    end } },
}, { __index = _G })
local send = assert(load(sv:sub(a, b - 1) .. '\nreturn sendPmPhoneAnnouncement', 'sv', 't', env))()
local sent, skipped = send({ message = 'Zkouška', logo = 'images/diamond-circle-logo.png' }, 'Správa')
assert(sent == 1 and skipped == 2, 'phone counts')
assert(calls[1].title == 'Správa' and calls[1].text == 'Zkouška' and calls[1].app == nil and calls[1].route == nil)
assert(calls[1].icon == 'https://cfx-nui-monitor/nui/images/diamond-circle-logo.png')
print('PASS pm_phone')

-- Client: feed
local cl = assert(io.open('resource/cl_main.lua', 'r')):read('*a'):gsub('\r', '')
a = assert(cl:find('local function isImageUrl', 1, true))
b = assert(cl:find('local function tryBulletinAnnouncement', a, true))
local first = assert(cl:find("RegisterNetEvent('txcl:showGtaAnnouncement'", 1, true))
local last = assert(cl:find("RegisterNetEvent('txcl:showDirectMessage'", first, true))
local events, parts, post, entry, nuiReply = {}, {}, nil, nil, nil
env = setmetatable({
    IS_FIVEM = true,
    RegisterNetEvent = function(n, f) events[n] = f end,
    TriggerEvent = function() error('unexpected fallback') end,
    playAnnouncementSound = function() end,
    tryBulletinAnnouncement = function() return false end,
    GetResourceState = function() return 'started' end,
    HasStreamedTextureDictLoaded = function() return true end,
    GetGameTimer = function() return 0 end, Wait = function() end, SetTimeout = function() end,
    promise = { new = function() return { resolve = function(self, v) self.v = v end } end },
    Citizen = { Await = function(p) return nuiReply end },
    sendMenuMessage = function(n) assert(n == 'prepareFeedPicture') end,
    CreateRuntimeTxd = function(n) return n end,
    CreateRuntimeTextureFromImage = function() return 1 end,
    AddTextEntry = function(_, v) entry = v end,
    BeginTextCommandThefeedPost = function() parts = {} end,
    AddTextComponentSubstringPlayerName = function(t) assert(#t <= 99 and utf8.len(t), 'chunk'); parts[#parts + 1] = t end,
    EndTextCommandThefeedPostMessagetext = function(...) post = { ... } end,
    EndTextCommandThefeedPostTicker = function() end,
}, { __index = _G })
assert(load(cl:sub(a, b - 1) .. cl:sub(first, last - 1), 'cl', 't', env))()
local show = events['txcl:showGtaoAnnouncement']
local long = ('Příliš žluťoučký kůň úpěl ďábelské ódy. '):rep(8)
show(long, 'Lester', nil, 'CHAR_LESTER', nil)
assert(post[1] == 'CHAR_LESTER' and post[2] == 'CHAR_LESTER' and post[6]:find('Oznámení serveru', 1, true))
assert(table.concat(parts) == "<font face='Montserrat-Medium'>" .. long .. '</font>')
assert(entry == ('~a~'):rep(#parts))
nuiReply = 'data:image/png;base64,AAAA'
show('a', 'b', nil, 'https://img.dcrp.cz/x.png', 'Pod')
assert(post[1] == 'txadmin_feed_1' and post[6]:find('Pod', 1, true))
nuiReply = false
show('a', 'b', nil, 'https://img.dcrp.cz/x.png', 'Pod'); assert(post[1] == 'txadmin_feed_1', 'cache')
show('a', 'b', nil, 'https://bad/x.png', 'Pod'); assert(post[1] == 'CHAR_DEFAULT', 'fallback')
events['txcl:showGtaAnnouncement']('Řádek', 'Správa')
assert(table.concat(parts):find('Řádek', 1, true))
print('PASS feed')
