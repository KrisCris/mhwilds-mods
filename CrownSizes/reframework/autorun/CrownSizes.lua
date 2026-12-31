---@diagnostic disable: undefined-global

-- Crown Sizes: Monsters & Fish 2.1.1
-- Author: _connlost
-- Credit to lingsamuel for the original script

-- The game gives every creature a random number when it appears and works out its size from that number, now and
-- whenever it needs the size again. So this script never changes a size: it hands the game a number that gives the
-- wanted crown by the game's own tables. The creature keeps that size without the script, and creatures that already
-- have a number (caught fish, saved monsters, everything another player's game made) are left alone.

local M32 = 0xFFFFFFFF
local NORMAL, LARGE, SMALL, EITHER = 1, 2, 3, 4
local QUEST = 2 -- app.net_session_manager.SESSION_TYPE

---------------------------------------------------------------------------------------------------------------------
-- settings: two boxes each for monsters and fish, both ticked means one of the two at random

local FILE = "CrownSizes.json"
local settings = { Fish = { BigCrown = false, SmallCrown = false }, Enemy = { BigCrown = false, SmallCrown = false } }

do
    local saved = json.load_file(FILE)
    for kind, values in pairs(settings) do
        local from = type(saved) == "table" and saved[kind]
        for name in pairs(values) do
            if type(from) == "table" then values[name] = from[name] == true end
        end
    end
end

local function get_mode(kind)
    local s = settings[kind]
    return s.BigCrown and (s.SmallCrown and EITHER or LARGE) or (s.SmallCrown and SMALL or NORMAL)
end

---------------------------------------------------------------------------------------------------------------------
-- the game's random numbers and tables

-- The generator's four values after it was started with a creature's number.
local function start(seed)
    local x, a, b, c, d = (seed ~ 0xAC9365) & M32, 0, 0x159A55E5, 0x1F123BB5, 0x05491333
    for _ = 1, 100 do
        x = x ~ (0x65AC9365 >> (x & 3))
        x = (x ~ (x << 3) ~ (x << 4) ~ (x >> 3) ~ (x >> 4)) & M32
        local t = (x ~ (x << 15)) & M32
        a, b, c, d = b, c, d, t ~ (t >> 4) ~ d ~ (d >> 21)
    end
    return a, b, c, d
end

-- One draw: a is the oldest of the four values, d the newest.
local function draw(a, d)
    local t = (a ~ (a << 15)) & M32
    return t ~ (t >> 4) ~ d ~ (d >> 21)
end

-- A size table (cRandomSizeData) as a list of { scale, chance }.
local function read_table(data)
    local array, list = data and data:get_field("_ProbDataTbl"), {}
    for i = 0, (array and array:get_size() or 0) - 1 do
        local e = array:get_element(i)
        list[#list + 1] = { e:get_field("_Scale"), e:get_field("_Prob") }
    end
    return list
end

local function lottery(list, r)
    for _, e in ipairs(list) do
        r = r - e[2]
        if r < 0 then return e[1] end
    end
    return list[#list][1]
end

-- The smallest and the largest size of a table that can occur.
local function range(list)
    local low, high
    for _, e in ipairs(list) do
        if e[2] > 0 then
            low, high = math.min(low or e[1], e[1]), math.max(high or e[1], e[1])
        end
    end
    return low, high
end

-- Tries the wanted side, or both in random order. find(side) returns nil if that side has no crown.
local function pick_side(mode, find, pick)
    if mode ~= EITHER then return find(mode) end
    local first = (pick or math.random(0, 1)) & 1 == 0 and LARGE or SMALL
    local a, b = find(first)
    if a then return a, b end
    return find(first == LARGE and SMALL or LARGE)
end

-- Numbers whose first draw of 0-999999 is one of the four highest or lowest. The largest and smallest fish are that
-- rare (4 to 16 in a million), too rare to search for while playing. Every number is checked against the game's
-- current tables before it is used. The second draw decides how thick a fish is, from 90 to 120 percent, and so its
-- weight. These are all the numbers there are for a largest fish of 116 percent or more: heavier than any other fish.
local function seeds(text)
    local list = {}
    for hex in text:gmatch("%x%x%x%x%x%x%x%x") do list[#list + 1] = tonumber(hex, 16) end
    return list
end
-- <seeds>
local LARGEST = seeds[[
F3B9C0A8DC7F6E378EFF287F669D875E0C0CBD4B49FE661B001B0FE3492AEC798424E117A54245147C5B6ADA58FE5C80A2F49B3D8275B1B2
68EEDF11EFFB2B30FB75557919D20BFEBB2BF05088649858EB6C01EAFEB2B75FC329FD29C9A1D882C446465B6669AD2B334D690DD804ADC3
D198F0EEB89F720CBDE4C244240032532BA66288F56DEC81E76D8577BC166A6C564948CA31DE84E6176251AFF1231D56D43B1286F2B333C2
4397FE7F2284FE1502BCE71AE9D874BDC1E5A4333C157A058A1C4277CA6B3523CF0EEBCD93221F670820C9890FBD5F389B219ECA15C5B956
CDDA1B764DD4C040875C0E6E33AE654DEA58C95858458DD997AB070791FA57A2AD19561A75E5A398D50FDA3467A25F3DC9DD37C7E1D65848
4238B104CF40C6889282B8DB26484D61E5DF70494B867846CCD0E81C6985DC6F9659AF2F682A9314B8C7E0AFB69C55D562430B708387199A
DFB58396734331EBE4FDABE3DC038172A3D9F533869B66B586FCA9D2AF998C7C5E58CEF35B7A113985482B8EA1A12F1CC53D34119FC2F4C2
937A8DC4003C3C4973B71B9EF7C2035CB72B53682DCB3B599A600EAD78786E69B607438632B1AC21894888B666B6A581C767BE75E2605AAC
3CDF3CC427B1D0209C963E03B93FD5B05C20D0AE90969D3B
]]
local SMALLEST = seeds[[
21F1E04BF2BAB8240288B9BC1A081AC5769DC2FA67D78717E3A9D0AE347E9CCA21DD301DD9A016E2E80724770A4DA6DAE31D082C45AD276A
A0C0E78178CD0400997656599E5E2845FE43C8504CDE2CF76F059AA362FC303B6421C220CA6A6A8B663954DDE1368845EAC0C34FEC9DBF84
E84B77E6EFD3E5103E6F8BD948492D922EC46BC3741A1E7F2F11E249FB39B9DC2EF32E2D0A566EB3BB04CCD76ADFB7897C1B52046AD355B5
3CEDF0CF923F9FF2367D44797CFF2DFAF0A2228751183129ADD8C8989C4891CBEDCB44DD1A4A49DB2BBAE4A06DB864B36686C44E9429B874
4217314B436C00212C866A531B0A82C1421EF1975C0185A6BD34EF0C2A767791DF8ABE87E118AE43B0062CA4EC1F419291FC1316F5BCBD35
E141B3B993C7AB54620DBA84D406E34E5485A713AB412F187DA207BD9167D75CEE2A3EA32AE702C17454B3A79030198D59D88E426A7751ED
C6020222221C999DA880768E5CB96310208EBD10415CE1142B50B59101905EB0BB4490E5A587C5ACF3B54B45571C4A25F5AF0B6DCE315D39
56956BB202106AD06338E19FE379D62CDDDF4EA70CEF7B15A5B39615A5F19268A8E2558B2BE95181B743525B2E63852175885C9C2A415BFB
1EDED30E81A928397B2630002FEAAFAC8729E3D9A04CF31680923BCAD8C05ED512B334D3170108048094CCD837D740259E365B74FD856F59
3E123E2A73DB311B19872FBB65A7CE27B14E91317713C0FF2C1839F1B602240935748091F11A2B517218D4D81C85C9FCDC06ABEB0C66FF42
55E410C72FDF1B2807D8B1DFB12ABA491A311C1BA4CE2931B944036F929E709A051FF3DE597848DD5B115EB05F9FB8DD619BA3130862BB88
13E961B4CF27BD3F1606844ABED5C213A0B365C93511A4C1AD2A49BF730253265420FFC0580F16ED55CDB062C801DD19313A8DD69D12CB2F
4D1DADA3C07C347D444F6AEA65E5AF2EBD04E6B8463B5A016049F251FDDA5D6CA2215832785384116944AD15DCCE5044E39E984D9803E346
FAA5190F62DAB8CE954860B72F7484C1BD11BBFEFF1E75FA36D317B83A42B1FB63B9F33C539A94673B04945B73627522B59C21B01744240B
2535296E78D35C59369005BB7F6160BD44B1704509738F1550223143E6EA14A135FEA216312E91FA0DAD8070392A55F7AB39101E4C0B9B99
450B35189B292B7CDA5CDDC0FF1FB76C76AD2376E6C3ED4DB084D1D917651B71BC94EDEBA70E989E6772CF323985901462625E786DEE19F6
FD396AADC17D0C9383DDA7E439268E894F00A5063462B98B6863806EB44C063168A4EF563B4FCBEC734A23E4D3297FAA086E8C8EA1FCF1DC
FD30B4FB5B7A339E6FC79C81343219CF358A5B3AB6AFA6444AE09ED9A7822E5B2237DBB1C10E89C0C7F741A0209B99F8FB3DBFB9619581BC
CFC2059E8A4C5CA412C7F30860D88DF887CDF4E1730E237C88AF19139477DC2EEE278D215E96B9B075649A782985CB8FC6B55F3AF4905F3F
3B1F0B2F22F27E01B4FF7BA0E90F3565508E52C0FAAB809AD8159788E475FBD0A7F87C8C5CFF19277D1E4DF87BF78056C66B13EAA5BCBF6E
ED16F7CE793D12CECFCF47F14721A2EC64E2D3F57E597DAC1A1D484C4DB1E48DDF83FE388D23CD0942A32335054295FB97A5A58EF0546F91
7CB744C203A79CC984542E42F5EFCB7B6FA322A4E75BD81EA4E32D6580EB3222300E9EFD20472EBE14021F2C2EF08CC2FD0DFD7C7B206517
EC6BA6EB91D5AF522A51F06FF13416B49E6909CF37BBFD73D5A19296B5A4370A4DA70A2A053A602D5DA6D9C166C8B6F4CCADDCF5F8E52EC6
24B8CAADA4C1E076F738BE6E762008B8B2FE3251DC9E9959BE5C1351AE612BF1C465AA57E07697D8491DC4F7B1C71C2458CFC3D24537747B
949AE14EA709576EB139655197DE237F2425DDDF0A47169B91B97E72EDEB43A283D90849B761FD87801592EA2D409BAB5F06132D82DEAC4D
03CA7C3BD3BD8FDE6A437D038265D26BD746AEFF26E4853F79C4AF5FB2B216D17391177034C31809CF57CD6AA99D0F3C2B4BF6E228CEF192
E4173112C3288F7FA6B89A66E66BAB1B55AE4D14321864FE04B149824D29ADB18FEBB4B924E2D09B172DD0FD9990900DBCDD01E82AE48704
710E0DCD651BFE35037C165C966BFB3BA0F2FC99998AECADD3B119D392592592955ACBC0FE5D3A11ED0CA254DD9DDBD44ACF9655FB33C36D
9C772177948FE035665F8F72C9C2F507F44D154AF68F6A263ACC5A36DC303C349A5A7F75320D57CB208595B606431888F22D3433DB291DC9
9B9249B6429AF7C9D72CC169E7072B3A02CBBDA1E580C84A1454746C6CA124DD15855983F28515A70BAC9FB62DC43F5E2F1418DB5A91A933
C0C57B129150E44E7BDF5F2870E92DF830ABF956CDB76FC2934FB363988BC10626C2F099815BE040D544D852D598660200891AA94B07131E
918A98F7BBEF8D591B84915DC908842738FF24408DEF1A6C415B11A62228B4D40964E0AF8BB88627446B7736C7803DD807B8CA8D84D62C20
2178E41A57FE9DB495E5FC3F53BDCD3CE0AD4A9EAFD83E01BFFF3CD11C2669A08E77F52204DF75113C5B7D3A2974AE244FAED78D21F2C589
127993C3F4BF9BB5344545B6E07D3898EB833E3195D0EB1E79FD729F7274576E9F75C672091BB073058A296489EE8939844833FB6DC1B8F4
2BC1EE8291E1FEDC5F05006B0E924DE1704271236D94ECC0C020138E4E41578EFDE3E2906D1D5B6577849A05FB6A83553717740681CB2796
CFFB3173C715334FCB60823C24AFB5F53EA048305FE24A58D28118E03DDD36DDA9B6356C42A11F0A91F4F7BE2A45E90691A98490B96D22E3
725F4C02CD1E6FC7CB6FCEFCFE485900B85C20831365D5EF8CA9C9C6D6E7FC7586A1211173F59CEFBFBF68311DC7B1D1F3618E7C72EE5169
46CFD00A19B03AA0E1400DF6B19E03B430BADBFE21A02A7F1A31A2CECD4021FEE8974E06164D222AC5965C234C0DD3E38FE205811D15F6FB
4F4F1F86A4FAD41E63503A19574F6B1F379235F42B91F4B0A0F5217F6D0964A893D0C3F85A310123B9DB0269F23298862B2FCDFCC81AC6D9
8ECEBECF566903D0D578720965E1F4F495873E4B47C5E354D6534B914FC791602EDB20405C4B0AAAD5F17249BF7E1E47229A042FF000F285
215D7E7A0CAC0577BDAFBABE01139AB9076E8EFC91BF67AE25B400483FE5197FC700068A6A98326E954C8D7FEECF52453E950C2A6E0CE203
ABB1F01F1D81A5B634E6733F88F7FCFDF9DFB602ED3B9873B8F9FD289C6115C87AD9BE017B608288EF7BAFBAB7DC78A3107C62F351E26EF4
E8F1D1FF9DDBB10C9A990FC02B3C67FD0696DFFA21C9948DFEF80CB6DFCA04006AA113830A3BBAD168C44ACE2CBB97FF0D512F4EBE0F2E5B
3B3AE850EE3DBA1874EEE0747AC56DBE9ACFEC549FE164F3010872EA162A644691966D4AC0068A388534CD45642D010A9F70582702D24E7F
8B978E9EDBC23A2A7CBD5DB601C42A990F127582FD5C851E7FC391E5C6549B63D6CBAEE9133600C3AF7617DADB96F6C7D1B03ECEA64F9F84
B101BD37636818CA82355075C39DDA552FD9FAB3538DC228F73D48DC1C7D8A6B0AE9939DE9D9590FC6CBCB73DACF09AF4D29F83A06822E6C
2CD6CB04E9CACCD5A70AF640507391DF7BB38CE4E9BFB9ED02EA8311F3A0EED73B88300311A6130CFDA368EB651F4731924F98F05624653A
DE67686E64AE2D9BE7CFE3C7B60FA84DD35961E72DB91D799904520613E6039DFB158038765FF041DFFFF698C15709473A94855995AC1F05
C8619A6C609EFDAF79763923E65A294DCAA5C58562D8E438F0EB0EA029AE0E2928943CDBCAC2FD4236267AF029F559FE2085046DF76DE630
C81273AFE6D207640584AB8FADFF403C869105D65C9DD25469A6609E39B65EEA7D8AF123F8C89EBD0309E9E15280099741DCA46428B323C7
F9139DC97C435EEB256FA7598A0AF11B3D104727C683F58D03187BD0EA4370CF67F5347AF9BC4EC447DC5D82355B9B7F1ACCC337421353DD
711BCCC9DBDBC862BF1E698DF2DC85CB60D334A61A3EAB71EA521C528A86FC40C2E258C36EB3B741E6154C25A879407708378A9371DB7E06
33261B91BED125D7581FCBC44FFC8B220CCEACF11597C6D12561D4E80A1A502E2A7EA0B9925CF2C728EEC0D4C8F72F1C82A658C9592B8B07
58665C707F6736DC152EB436106C81F5DFCB06650E74171EBBFD6CA6F78191C6D41AE6A1AC310DCB5438D2F68D1CE429082C96F430829A6C
99FC25F6265320A4252F317CD01E02F0ED3E3C8D70ABC68239BB2ACD5A25F31D2AE1004ABF12AD4B881304C86482BFBA1C74356933A184C9
8E467C0E404D6F6E3ED6533195C25A493E9B6F3D07D819EB252424495586FBE415C647398CAB89419D00AFFB59A686DAB58B361FA0F81D67
F3399A7A7AECDD1E16B4D524D6C1FEA9174EA05F4EF2929222B3E7759D12471ABCF2BE62BD004207E806BB8BA6534C3369219B4FD88B999C
A3AE69A3B736F15BF2EB753D60176C656122F21B4F693B510BB2BBF721B3CE2D96BD2F6C1CC7949E71C8743A74C7962484BDD59744513084
DE03E02C7008F6C9EB9977420899A0B5FF599D1CF12C9859EE84161999523CE39652C728EE69BC7E718F99ABBA37F59C917EFD70EED93964
ECA43B12D933A245CE8BF63D854F654FEAD01A954F859DA10A46C4C984702424ACD84CC9CC353E9F5506865C44DBD455889565A9D31F3F06
D831D311761C639A4671B78553640006323E0700F30B9D4370ABC312A73C150D0B54EE644D0CDEF33F0BDE71309E2BFCDFBB9534EA3ADCAB
542F4BD405C599C05BBE03A85BCE5F62D1D4ADAB311EB908A8B01893D97B20EAF4357622E201C3A5C7EEE403AEFD9C60162565A5B9EDE9E6
AE2B173FBE38B7E7764154E62381E89F0498DB52F50C1522DA14B1E8ABE85B0BFED34442197E52C7523CAA63A3B6C207CA189B953A8713B8
B3FC9BA988DE194E02C6F8124D271DF2022CDF6B40F49A8D9F7488B78A8D616301195F2C5D9A5DF0A5FDEB9356A32093FBDFE2970D053749
149C3055BFE30A4BA535D81DC8CBF3B34EBD2E3DF8E40C8C99E09F55415D85C2912A3EBD86E1401720F2CA3CC4234CB5147FE691122F666E
2F7DC7F5A7886EC78C8C8A566BC11E16BB12F3729508F54BCF42630AB622F37D975EEB5B8FA2C66E77F9EBCD6B188CBC4C15FA91A1DC6FC4
F9A3A4356DE2E1DCF69F25F21E6E3E2D9CC2C2B7E109E4280B02DB03E37613374B85D90ED2790F8FC4D6E98AF65568B04CE207953AE85DEA
16AD2A4CB971B5A3B89E423104114713F5E1BE0C3CA45BA4B2FC13F44CED474082C7FEC3B3C8BBD0E1BF37414D75DB9FF6E88EB3CCCEB9AE
410419C517DD2D849A1CBDA6C7C1D5758E468A152FD1C2023850D7F12C4C1576FF2A83190FF775132D1D6BA4E6773E2E5681A63151A1F52C
6763419CD6F495D88B4D4B7DEFCD203899FE69CD644B1B680DA673ACEE0154220BE980E4C2FAC0B2F084637A0FD8B9E2D5AE9FA0C798AEA6
07DE2AE58AF6E5084461C7B8A80C52C4CE55352A7FE341DE04685927EE01F4AFDD37EDF91DA6EA353B83C3C567DCDBAC950152E8F33CCCFA
389E2D1EA2FD7E62D65E8FFBD386D0CA46A33450D2C446C8
]]
-- </seeds>

---------------------------------------------------------------------------------------------------------------------
-- game access

local stopped   -- why the script switched itself off
local other = 0 -- creatures that got another size than the one chosen here

local function typedef(name)
    return sdk.find_type_definition(name) or error("type not found: " .. name)
end

local function method(type_name, name)
    return typedef(type_name):get_method(name) or error("function not found: " .. type_name .. "." .. name)
end

local offsets = {}
local function offset(obj, field)
    local td = obj:get_type_definition()
    local key = td:get_full_name() .. "." .. field
    if not offsets[key] then
        local f = td:get_field(field) or error("field not found: " .. key)
        offsets[key] = f:get_offset_from_base()
    end
    return offsets[key]
end

-- Optional values (System.Nullable of a 32 or 16 bit number): a flag, then the number.
local function has(obj, field) return obj:read_byte(offset(obj, field)) ~= 0 end
local function number(obj, field) return obj:read_dword(offset(obj, field) + 4) & M32 end
local function set_number(obj, field, value)
    obj:write_dword(offset(obj, field) + 4, value or 0)
    obj:write_byte(offset(obj, field), value and 1 or 0)
end

-- A System.Guid field, or nil if it is empty.
local function guid(obj, field)
    local at = offset(obj, field)
    if obj:read_qword(at) == 0 and obj:read_qword(at + 8) == 0 then return nil end
    return obj:get_field(field)
end

local function enum(name)
    local values = {}
    for _, f in ipairs(typedef(name):get_fields()) do
        if f:is_static() then values[f:get_name()] = f:get_data(nil) & M32 end
    end
    return values
end

local function by_fixed(name) -- { stored value = value while running }
    local now, map = enum(name), {}
    for key, fixed in pairs(enum(name .. "_Fixed")) do map[fixed] = now[key] end
    return map
end

local function arg_field(name) return "<" .. name .. ">k__BackingField" end
local A_NUMBER, A_FORCED, A_FIXED = arg_field("NetSyncRandomValue"), arg_field("ForceModelRandomSize"), arg_field("ModelFixedSize")
local A_RANK, A_TABLE = arg_field("ModelRandomSizeDifficultyRankId"), arg_field("ModelRandomSizeTblId")
local QUEST_NUMBER = "_NetSyncRandomValueByQuest"

local monster_crown, fish_crown, size_again, quest_index, ids, ranks

local function manager() return sdk.get_managed_singleton("app.EnemyManager") end
local function session() return sdk.get_managed_singleton("app.NetworkManager"):call("get_SessionService") end
local function setting(name) return manager():call("get_Setting"):get_field(name) end

---------------------------------------------------------------------------------------------------------------------
-- monsters

-- The size table the game will use for a monster. rank and tbl are the Guids it is created with.
local function monster_table(em, legendary, rank, tbl)
    local info = setting("_Size"):call("getSizeData", em)
    if not info or info:get_field("_IsDisableRandom") then return {} end
    local sizes = setting("_RandomSize")
    if rank then
        local rate = setting("_Difficulty2"):call("getDifficultyRate", rank)
        local reward = rate and rate:get_field("_RewardRank")
        if not reward then return {} end
        return read_table(sizes:call("getRandomSizeTblData_Boss", info:get_field("_EmId"), legendary,
            ranks[reward:get_field("_Value") & M32] or 1, rate:get_field("_RewardGrade")))
    end
    return tbl and read_table(sizes:call("getRandomSizeTblData", tbl)) or {}
end

-- For one side: which of the 100 possible draws give the largest (smallest) size, or with "any" every size that
-- counts as that crown. nil if the largest (smallest) size is not a crown.
local function monster_draws(em, list, side, any)
    local low, high = range(list)
    if not low then return nil end
    local function crown(size)
        local c = monster_crown:call(nil, em, size)
        if side == LARGE then return c >= 2 end
        return c == 1
    end
    local best = side == LARGE and high or low
    if not crown(best) then return nil end
    local hits = {}
    for r = 0, 99 do
        local size = lottery(list, r)
        hits[r] = size == best or any and crown(size)
    end
    return hits
end

local function monster_number(mode, em, legendary, rank, tbl)
    local list = monster_table(em, legendary, rank, tbl)
    return pick_side(mode, function(side)
        local hits = monster_draws(em, list, side)
        for _ = 1, hits and 3000 or 0 do
            local seed = math.random(0, M32)
            local a, _, _, d = start(seed)
            local r = draw(a, d) % 100
            if hits[r] then return seed, lottery(list, r) end
        end
    end)
end

---------------------------------------------------------------------------------------------------------------------
-- fish, the only other creatures the game has sizes for

local function fish_table(em)
    local tables = setting("_RandomSizeFish"):get_field("_SizeDataArray")
    return em >= 0 and em < tables:get_size() and tables:get_element(em) or nil
end

-- shared: a number all players have for this fish. The same boxes ticked then give the same fish.
local function fish_number(mode, em, shared)
    local info, list = setting("_Size"):call("getSizeData", em), read_table(fish_table(em))
    local low, high = range(list)
    if not info or not low then return nil end
    local base, pick = info:get_field("_BaseSize"), math.random(0, M32)
    if shared then
        local a, _, _, d = start(shared)
        pick = draw(a, d)
    end
    return pick_side(mode, function(side)
        local from, best = side == LARGE and LARGEST or SMALLEST, side == LARGE and high or low
        for i = 1, 20 do
            local seed = from[((pick >> 1) + i) % #from + 1]
            local a, b, _, d = start(seed)
            local d1 = draw(a, d)
            local d2 = draw(b, d1)
            if lottery(list, d1 % 1000000) == best then
                -- the length in millimetres as the game shows and records it
                local mm = math.floor(((best * 0.01 + (d1 % 100) * 0.0001) * base + (d2 % 1000) * 0.001) * 1000)
                local c = fish_crown:call(nil, em, mm)
                if side == LARGE and c >= 2 or side == SMALL and c == 1 then return seed, best end
            end
        end
    end, pick)
end

---------------------------------------------------------------------------------------------------------------------
-- quest monsters: the host's game draws one number per quest and gives it to everybody who joins, and each game works
-- out the monsters from it. So the host picks that number, before anybody else has it.

local others = true -- whether somebody else may already have the quest's number
local plan          -- { key, number, sizes = { [creature index] = size } }

local function plan_quest()
    local mode, em_manager = get_mode("Enemy"), manager()
    if mode == NORMAL or others or not session():call("isSessionHost", QUEST, false)
        or not has(em_manager, QUEST_NUMBER) then return end
    local director = sdk.get_managed_singleton("app.MissionManager"):call("get_QuestDirector")
    -- an Environment Link is a quest session too, but without a quest
    if not director or not director:call("get_IsActiveQuest") then return end
    local quest = director:get_field("_QuestData")
    local key = quest:get_address() .. "/" .. mode
    if plan and plan.key == key and plan.number == number(em_manager, QUEST_NUMBER) then return end

    local array, targets = director:call("getActiveQuestMainTargetDataList"), {}
    for i = 0, (array and array:get_size() or 0) - 1 do
        local t = array:get_element(i)
        local em, role, legendary = ids[t:get_field("_EmID") & M32], t:get_field("_RoleID"), t:get_field("_LegendaryID")
        -- the game's own exception: the leader of a Doshaguma pack always has the normal size
        if em and t:get_field("_IsUseRandomSize") and not (em == 16 and role == 1) then
            local id = t:get_field("_RandomSizeTblId")
            local tbl = id and guid(id, "Value")
            local rank = not tbl and guid(t:get_field("_DifficultyRankId"), "Value") or nil
            local index = quest_index:call(nil, 2, em, t:get_field("_GroupID"), i)
            targets[#targets + 1] = { em = em, list = monster_table(em, legendary, rank, tbl), index = index | 1 << 28 }
        end
    end
    local wanted = {}
    for _, t in ipairs(targets) do
        -- With several monsters one number has to suit all of them, so any size that counts as the crown will do.
        t.hits = pick_side(mode, function(side) return monster_draws(t.em, t.list, side, #targets > 1) end)
        if t.hits then wanted[#wanted + 1] = t end
    end
    if #wanted == 0 then return end

    local best, most = nil, 0
    for _ = 1, #wanted > 1 and 5000 or 3000 do
        local value, count = math.random(0, M32), 0
        for _, t in ipairs(wanted) do
            local a, _, _, d = start((value + t.index) & M32)
            if t.hits[draw(a, d) % 100] then count = count + 1 end
        end
        if count > most then best, most = value, count end
        if most == #wanted then break end
    end
    if not best then return end
    plan = { key = key, number = best, sizes = {} }
    for _, t in ipairs(wanted) do
        local a, _, _, d = start((best + t.index) & M32)
        plan.sizes[t.index] = lottery(t.list, draw(a, d) % 100)
    end
    set_number(em_manager, QUEST_NUMBER, best)
end

---------------------------------------------------------------------------------------------------------------------
-- when a creature gets its number

local function choose(em, shared)
    if fish_table(em) then
        local mode = get_mode("Fish")
        if mode ~= NORMAL then return fish_number(mode, em, shared) end
    end
end

-- The number for a creature that is being created, and the size it gives. nil: the game draws one itself.
local function number_for(ctx, arg, sync)
    local basic = ctx:get_field("Basic")
    if has(arg, A_NUMBER) or has(arg, A_FORCED) or has(arg, A_FIXED) or has(ctx, "RestoreModelRandomSize") then return end
    if basic:get_field("Category") == 0 and has(basic, "NetSyncRandomValue") then return end
    local em, shared = basic:get_field("EmID"), nil
    if sync == 2 then -- every player's game makes its own, in a quest or an Environment Link all from the same number
        if session():call("getHostIndex", QUEST, false) >= 0 then
            if has(manager(), QUEST_NUMBER) then
                shared = (number(manager(), QUEST_NUMBER) + basic:get_field("UniqueIndex")) & M32
            end
            -- Monsters must be the same for everybody. Fish are never sent to the others: each game draws its own
            -- again whenever one comes back.
            if (shared or others) and not fish_table(em) then return end
        end
    elseif sync == 0 or sync == 1 or sync == 3 then -- one game makes it for everybody
        local net = ctx:get_field("NetInfo")
        local host = net:get_field("_HostMemberIndex")
        if host ~= -1 and host ~= net:get_field("_SelfMemberIndex") then return end
    else
        return
    end
    local rank, tbl = guid(arg, A_RANK), guid(arg, A_TABLE)
    if not rank and not tbl then return choose(em, shared) end
    local mode = get_mode("Enemy")
    if mode ~= NORMAL then return monster_number(mode, em, arg:get_field(arg_field("LegendaryID")), rank, tbl) end
end

-- Another mod may set a size of its own while the game works it out. That size stays, it is only counted for the menu.
local function compare(ctx, size)
    if ctx:get_field("ModelRandomSize") ~= size then other = other + 1 end
end

local function active()
    return not stopped and (get_mode("Fish") ~= NORMAL or get_mode("Enemy") ~= NORMAL)
end

local function guard(fn)
    return function(...)
        if stopped then return end
        local ok, problem = pcall(fn, ...)
        if not ok then
            stopped = tostring(problem)
            log.error("[CrownSizes] " .. stopped)
        end
    end
end

local function hook(type_name, name, before, after)
    before, after = before and guard(before), after and guard(after)
    sdk.hook(method(type_name, name), function(args)
        local storage = thread.get_hook_storage()
        storage.crowns = nil
        if before then before(args, storage) end
    end, function(retval)
        if after then after(thread.get_hook_storage()) end
        return retval
    end)
end

local function flag(ptr) return sdk.to_int64(ptr) & 0xFF ~= 0 end
local function int(ptr) return sdk.to_int64(ptr) & M32 end

guard(function()
    monster_crown = method("app.EnemyUtil", "checkCrownType(app.EnemyDef.ID, System.UInt16)")
    fish_crown = method("app.EnemyUtil", "checkCrownTypeFish(app.EnemyDef.ID, System.Int32)")
    size_again = method("app.AnimalUtil", "lotteryFishIndividual(app.cEnemyContextHolder)")
    quest_index = method("app.EnemyUtil", "makeDynamicContextId")
    ids, ranks = by_fixed("app.EnemyDef.ID"), by_fixed("app.QuestDef.EM_REWARD_RANK")

    -- a creature is created: setupNetSyncRandomValue(context, how it is created, who decides)
    hook("app.EnemyManager", "setupNetSyncRandomValue", function(args, storage)
        if not active() then return end
        local holder, arg = sdk.to_managed_object(args[3]), sdk.to_managed_object(args[4])
        local ctx = holder:get_field("_Em")
        local seed, size = number_for(ctx, arg, int(args[5]))
        if seed then set_number(arg, A_NUMBER, seed) end
        storage.crowns = { holder = holder, ctx = ctx, arg = arg, seed = seed, size = size }
    end, function(storage)
        local s = storage.crowns
        if not s then return end
        if s.seed then
            set_number(s.arg, A_NUMBER, nil)
            if fish_table(s.ctx:get_field("Basic"):get_field("EmID")) then size_again:call(nil, s.holder) end
            compare(s.ctx, s.size)
        elseif plan and s.arg:get_field(arg_field("IsMainTarget")) then
            local basic = s.ctx:get_field("Basic")
            local index = basic:get_field("UniqueIndex")
            local size = plan.sizes[index]
            -- only monsters made from the planned number, not ones that brought their own
            if size and has(basic, "NetSyncRandomValue") and not has(s.arg, A_FORCED) and not has(s.arg, A_FIXED)
                and not has(s.ctx, "RestoreModelRandomSize")
                and number(basic, "NetSyncRandomValue") == (plan.number + index) & M32 then
                compare(s.ctx, size)
            end
        end
    end)

    -- a fish comes back after it was caught or swam off: every player's game draws a new number of its own, in quests too
    hook("app.AnimalUtil", "lotteryIndividual", function(args, storage)
        if active() then storage.crowns = sdk.to_managed_object(args[2]) end
    end, function(storage)
        local holder = storage.crowns
        if not holder then return end
        local ctx = holder:get_field("_Em")
        local basic = ctx:get_field("Basic")
        local seed, size = choose(basic:get_field("EmID"))
        if not seed then return end
        set_number(basic, "NetSyncRandomValue", seed)
        size_again:call(nil, holder)
        compare(ctx, size)
    end)

    -- evNetJoinMember(session, member, whether it is this player, id): the host draws and hands out the quest's number
    hook("app.EnemyManager", "evNetJoinMember", function(args, storage)
        storage.crowns = { session = int(args[3]), me = flag(args[5]) }
    end, function(storage)
        local s = storage.crowns
        if not s.me then
            others = true
        elseif s.session == QUEST then
            others = not session():call("isSessionHost", QUEST, false)
            plan_quest()
        end
    end)
    hook("app.cQuestDirector", "acceptQuest", nil, plan_quest)
    hook("app.EnemyManager", "createMainTargetContext", plan_quest)
end)()

---------------------------------------------------------------------------------------------------------------------
-- the menu: one row with two boxes for monsters, one for fish

local EFFECT = { [NORMAL] = "off, normal sizes", [EITHER] = "one of the two, at random" }

-- the game has no small crown for fish, only a smallest size
local SMALLEST = { Enemy = "Smallest crown", Fish = "Smallest" }

local function draw_row(name, kind)
    imgui.table_next_row()
    for i, box in ipairs({ { "Largest crown", "BigCrown" }, { SMALLEST[kind], "SmallCrown" } }) do
        imgui.table_set_column_index(i)
        local changed, ticked = imgui.checkbox(box[1] .. "   ##" .. name, settings[kind][box[2]])
        if changed then
            settings[kind][box[2]] = ticked
            json.dump_file(FILE, settings)
        end
    end
    imgui.table_set_column_index(0) -- text drawn after the boxes is at their height
    imgui.text(name .. "   ")
    imgui.table_set_column_index(3)
    imgui.text_colored(EFFECT[get_mode(kind)] or "", 0xFFA0A0A0)
end

re.on_draw_ui(function()
    if not imgui.tree_node("Crown Sizes: Monsters & Fish") then return end
    if stopped then
        imgui.text("Switched off after an error. Sizes are the game's own:")
        imgui.text(stopped)
    else
        if imgui.begin_table("crowns", 4, 1 << 13) then -- each column as wide as what is in it
            draw_row("Monsters", "Enemy")
            draw_row("Fish", "Fish")
            imgui.end_table()
        end
        imgui.text("Affects monsters and fish that appear from now on.")
        if other > 0 then
            imgui.text(("Got another size than chosen here, perhaps from another mod: %d"):format(other))
        end
    end
    imgui.tree_pop()
end)
