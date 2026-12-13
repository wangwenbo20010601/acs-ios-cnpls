-- Show the selected object's live element aura in the mobile information card.
local mod=GameMain:GetMod("ACSCnplsElementInfo")
local active,frame,nextCheck
local elements={{"Jin","金"},{"Mu","木"},{"Shui","水"},{"Huo","火"},{"Tu","土"}}

local function number(value)
    if type(value)=="number" then return value end
    if value~=nil then return Lib.ToNumber(value) end
end

local function withoutAura(old)
    local text=old.field.text
    if text==old.painted then return old.original end
    if text and old.added then
        local start,last=text:find(old.added,1,true)
        if start then return text:sub(1,start-1)..text:sub(last+1) end
    end
    return text
end

local function restore()
    local old=frame
    frame=nil
    if old and old.added and not old.field.isDisposed then
        local clean=withoutAura(old)
        if clean~=old.field.text then old.field.text=clean end
    end
end

local function card()
    local main=CS.Wnd_GameMain and CS.Wnd_GameMain.Instance
    local hud=main and main.UIInfo
    local shell=hud and not hud.isDisposed and hud:GetChild("n178")
    if shell and not shell.isDisposed and shell.visible and shell.onStage~=false then
        local inner=shell.asCom and shell.asCom:GetChild("n227")
        if inner and not inner.isDisposed and inner.visible then
            local game=world or WorldLua
            return inner.asCom,game and game:GetSelectThing()
        end
    end
    local cls=CS.Wnd_TipPopPanel
    local window=cls and cls.HasInstance and cls.Instance
    local pane=window and not window.isDisposed and window.isShowing and window.contentPane
    if pane and not pane.isDisposed and pane.visible then return pane,window.thing end
end

local function aura(item)
    local data=item.def and item.def.Element
    if not data then return end
    local kind,power,radius=data.Kind,number(item.ElementPower),number(data.Radius)
    local enumerated=CS.XiaWorld.g_emElementKind
    if kind==enumerated.None then kind=item.ElementKind end
    if not power or power<=0 or power>=math.huge or not radius or radius<0 then return end
    for _,entry in ipairs(elements) do
        if kind==enumerated[entry[1]] then
            local strength=string.format("%.2f",power):gsub("0+$",""):gsub("%.$","")
            return "五行影响 "..entry[2].." +"..strength.." · 范围 "..radius.." 格"
        end
    end
end

local function insert(original,line)
    if original:find(line,1,true) then return original end
    local display="\n[color=#FAF4C0]"..line.."[/color]"
    for record,to in original:gmatch("([^\n]+)()") do
        if record:find("聚灵：",1,true) or record:find("聚灵:",1,true) then
            return original:sub(1,to-1)..display..original:sub(to),display
        end
    end
    return original..display,display
end

local function refresh()
    local language=CS.TFMgr and CS.TFMgr.Instance
    local locale=language and (language.Language~="" and language.Language or language.lan)
    if locale~="cn" and locale~="cnpls" and locale~="cnpls_easy" then restore();return end
    local pane,item=card()
    if not pane or not item or not item.IsValid then restore();return end
    local title=pane:GetChild("n3")
    local name=item:GetName()
    if not title or not name or name=="" or not (title.text or ""):find(name,1,true) then restore();return end
    local field=pane:GetChild("ThingInfoTxt")
    if not field or not field.visible then field=pane:GetChild("ThingInfoTxt_En") end
    local line=aura(item)
    if not field or not field.visible or not line or not field.text or field.text=="" then restore();return end
    if frame and frame.field~=field then restore() end
    local original=frame and withoutAura(frame) or field.text
    local painted,added=insert(original,line)
    if field.text~=painted then field.text=painted end
    frame={field=field,original=original,painted=painted,added=added}
end

function mod:OnEnter()
    active,nextCheck=true,nil
    if xlua and xlua.private_accessible then
        pcall(xlua.private_accessible,CS.TFMgr)
        if CS.Wnd_TipPopPanel then pcall(xlua.private_accessible,CS.Wnd_TipPopPanel) end
    end
end

function mod:OnRender()
    if not active then return end
    local clock=CS.UnityEngine.Time.realtimeSinceStartup
    if nextCheck and clock<nextCheck and clock>=nextCheck-0.2 then return end
    nextCheck=clock+0.2
    if not pcall(refresh) then restore() end
end

function mod:OnLeave()
    active=false
    restore()
end
