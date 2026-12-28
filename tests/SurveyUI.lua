local sys=A.systems[profile.system]
local target=sys.byId[A.guides[sys.id].places[1].id]
local function findLabel(t,word)
    if t.Visible==false then return nil end
    if t.class=="TextLabel" and string.find(t.Text,word,1,true) then return t end
    for _,c in ipairs(t.children) do
        local hit=findLabel(c,word)
        if hit then return hit end
    end
end
local label=assert(findLabel(root,target.index.."   "..target.name.."   /"))
local before=label.Text
s.pos=Vector3.new(191,0,0)
UI.update(s)
assert(before~=label.Text,"map distance stale")
assert(verify()["L   Атлас    0/6"])()
assert(findLabel(root,"НАЙТИ"))
for _,id in ipairs(A.guideOrder) do
    local region=A.systems[id]
    assert(verify()[region.name.."    0/2"])()
    local site=A.surveyLeg(profile,id,A.guides[id].places[1].id)
    assert(verify()["Курс  •  "..site.name])()
    assert(not UI.isMap() and issued=="nav" and index==site.index)
    UI.toggleGuide()
end
profile.visits={[target.id]=true}
UI.update(s)
assert(findLabel(root,"ОТКРЫТО") and findLabel(root,target.landmark.note))
assert(verify()[sys.name.."    1/2"])
verify()["К карте"]()
assert(verify()["L   Атлас    1/6"] and findLabel(root,"открыто"))
UI.toggleGuide()
for _,guide in pairs(A.guides) do
    for _,place in ipairs(guide.places) do profile.visits[place.id]=true end
end
UI.update(s)
assert(findLabel(root,"Атлас собран"))
UI.toggleGuide()
assert(not UI.isMap())
s.pos=target.pos
s.speed=50
profile.visits={}
UI.update(s)
assert(findLabel(root,"Для атласа") and findLabel(root,"F    "))
s.nav=target.id
UI.update(s)
assert(findLabel(root,"АВТО    "..target.name.."   0 м"))
s.nav=nil
profile.visits[target.id]=true
UI.update(s)
assert(findLabel(root,target.name.."    /    L   Атлас  1/6"))
profile.visits={}
s.speed=0
s.pos=Vector3.zero
UI.update(s)
UI.toggleMap()
