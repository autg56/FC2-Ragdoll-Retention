-- Offline regression test. Mock Windows memory query and FCSE.
local path=assert(arg[1],"supply original Dunia.dll")
local f=assert(io.open(path,"rb"));local image=f:read("*a");f:close()
local source=assert(io.open("build/ragdoll_retention.lua","rb")):read("*a")
local BASE=0x10000000
local function mapped(a,n)
    local r=a-BASE
    local off=r
    if r>=0x1000 then off=r-0x1000+0x400 end
    return image:sub(off+1,off+n)
end
local A={lethal=BASE+0x69D303,commit=BASE+0x69D3B5,candidate=BASE+0xE4BF1,
  exit_now=BASE+0xE63F2,state_vehicle=BASE+0xCE56A2,state_pos=BASE+0xCE591E}
local pawn,vehicle,counters,sp=0x20000,0x30000,0x40000,0x50000
local function run(opt)
    local fake,logs,hooks,writes={},{},{},{}
    local current=100
    local function key(a) return tonumber(a) end
    local ffi={}
    ffi.cdef=function()end
    ffi.new=function(t,v) if t=="fc2rag_mbi32[1]" then return {[0]={}} end;return {v[1],v[2],v[3]} end
    ffi.sizeof=function()return 28 end
    ffi.cast=function(_,v)return v end
    ffi.copy=function(p,arr,len)
        if len==192 or len==256 then
            writes[#writes+1]=p
            for i=0,len/4-1 do fake[p+4*i]=arr[i] end
            return
        end
        if len==4 then writes[#writes+1]=p;fake[p]=arr[0];return end;assert(len==12,"partial vector write");writes[#writes+1]=p
        for i=1,3 do fake[p+(i-1)*4]=arr[i] end
    end
    ffi.C={VirtualQuery=function(p,out,n)
        if (opt.invalid and p>=opt.invalid and p<opt.invalid+0x1000) or p<0x10000 then return 0 end
        local q=math.floor(p/0x1000)*0x1000
        out[0]={BaseAddress=q,RegionSize=0x1000,State=0x1000,Protect=opt.readonly and 2 or 4}
        return n
    end}
    local mem={}
    mem.read_u16=function(a)return (string.unpack("<I2",mapped(a,2)))end
    mem.read_u32=function(a)
        if a>=BASE then return (string.unpack("<I4",mapped(a,4))) end
        assert(fake[key(a)]~=nil,string.format("undefined read %X",a));return fake[key(a)]
    end
    mem.read_f32=function(a)assert(fake[a]~=nil,string.format("undefined float %X",a));return fake[a]end
    mem.read_bytes=function(a,n)if a==opt.bad then return string.rep("\0",n) end;return mapped(a,n)end
    local oldnew=ffi.new
    ffi.new=function(k,v)
        if k=="float[55]" or k=="float[420]" or k=="float[560]" then return {} end
        if k=="rr04_header[1]" then return {header=true} end
        if k=="float[3]" and v then return oldnew(k,v) end
        if k=="uint32_t[1]" or k=="float[3]" or k=="size_t[1]" or k=="int64_t[1]" then return {} end
        return oldnew(k,v)
    end
    ffi.sizeof=function(b)return b.header and 108 or 28 end
    ffi.C.GetCurrentProcess=function()return 1 end
    ffi.C.QueryPerformanceFrequency=function(t)t[0]=1000000;return 1 end
    ffi.C.QueryPerformanceCounter=function(t)t[0]=current*1000000;return 1 end
    ffi.C.ReadProcessMemory=function(_,p,b,size,got)
        if size==220 then
            for j=0,54 do b[j]=fake[p+j*4] end
            got[0]=220
            return 1
        end
        if size==4 or size==12 or size==192 or size==256 then
            for j=0,size/4-1 do
                if fake[p+j*4]==nil then return 0 end
                b[j]=fake[p+j*4]
            end
            got[0]=opt.short and 0 or size
            return 1
        end
        b[0]={axes=opt.axes,lo=fake[p+8],hi=fake[p+12],x=fake[p+96],y=fake[p+100],z=fake[p+104]}
        got[0]=opt.short and 8 or size
        return 1
    end
    local loadfn,update
    package.loaded.ffi=ffi
    package.loaded.fcse={base=BASE,size=opt.size or #image,mem=mem,log=function(s)logs[#logs+1]=s end,
        on=function(k,fn)if k=="load" then loadfn=fn else update=fn end end,
        midhook=function(a,fn)if a==opt.refused then return false end;hooks[a]=fn;return true end}
    local env=setmetatable({os={time=function()return current end}},{__index=_G})
    local body=source:gsub("local seats15={}","local seats15={};registered=seats15",1)
    if opt.experimental then body=body:gsub("local EXPERIMENTAL = false","local EXPERIMENTAL = true",1) end
    body=body:gsub("local function install%(%)",[[for _,site in ipairs(probes) do
        local count=debug.getinfo(site.handler,"u").nups
        assert(count<=60,site.name.." upvalues "..count)
        if site.name=="seat_support" then testCount=count end
    end
    local function install()]])
    assert(load(body,"ragdoll_retention.lua","t",env))()
    assert(env.testCount and env.testCount<=60)
    assert(loadfn);loadfn()
    local function setvec(p,x,y,z)fake[p],fake[p+4],fake[p+8]=x,y,z end
    local function entity(c,ref,e,lo,hi,x,y,z)
        fake[c+8]=ref;fake[ref+0xC]=e;fake[e+8]=lo;fake[e+0xC]=hi;setvec(e+0x60,x,y,z)
    end
    entity(pawn,0x21000,0x22000,1,2,100,100,3)
    entity(vehicle,0x31000,0x32000,3,4,100,100,2)
    fake[sp+0x30]=-12;fake[sp+0x2C]=-12
    setvec(sp+0x18,104,100,3)
    local c={edi=pawn,eax=vehicle,esi=counters,esp=sp,ebx=pawn}
    local function lethal()
        if hooks[A.lethal] then hooks[A.lethal](c) end
    end
    local function commit()if hooks[A.commit] then hooks[A.commit](c) end end
    local function candidate()if hooks[A.candidate] then hooks[A.candidate](c) end end
    return {registered=env.registered,update=update,hooks=hooks,logs=logs,fake=fake,writes=writes,c=c,lethal=lethal,commit=commit,candidate=candidate,
        advance=function(d)current=current+d end,setvec=setvec}
end
local function has(r,s)for _,l in ipairs(r.logs)do if l:find(s,1,true)then return true end end;return false end
local r=run({})
assert(has(r,"READY 20/20 mode=SUPPRESS_VEHICLE"),table.concat(r.logs,"\n"))
r.lethal();r.commit();r.candidate()
assert(has(r,"health_commit pawn=00020000") and has(r,"delta=4.000") and #r.writes==0)
local function exit(t)
    t.hooks[A.state_vehicle]({esi=pawn,eax=vehicle})
end
local function foot(t)
    t.c.eax=0;t.lethal();t.commit()
    assert(not has(t,"health_commit pawn=") and #t.writes==0)
end
local t=run({})
for i=1,20 do exit(t) end
t.candidate()
t.fake[sp+0x1C]=pawn;t.fake[sp+0x10]=0x60000;t.setvec(0x600A0,105,100,3)
t.hooks[A.state_pos](t.c)
t.advance(2);foot(t)
local _,count=table.concat(t.logs):gsub("early_exit pawn","")
assert(count==1 and has(t,"early_candidate") and has(t,"early_state_position") and has(t,"recent_exit_lethal") and not has(t,"DISABLED"))
local x=run({});exit(x);x.advance(5);foot(x);assert(not has(x,"recent_exit_lethal"))
local y=run({});exit(y);y.fake[0x22008]=5;foot(y);assert(not has(y,"recent_exit_lethal"))
local z=run({});foot(z);assert(not has(z,"recent_exit_lethal"))
assert(has(r,"ms=0.000 actor="))
r.advance(0.25);r.setvec(0x22060,103,100,2);r.setvec(0x32060,103,100,2);r.update()
assert(has(r,"offset=(0.000,0.000,0.000) change=1.000"))
r.fake[0x32008]=91;r.advance(1);r.update();assert(has(r,"unavailable=vehicle"))
local a=run({short=true});a.lethal();a.commit();assert(has(a,"unavailable=actor"))
local b=run({});b.lethal();b.commit();b.advance(4);local before=#b.logs;b.update();assert(#b.logs==before and #b.writes==0)
assert(has(t,"group=recent_exit") and has(z,"group=no_vehicle"))
local u=run({});u.lethal();u.commit()
u.advance(.00325);u.update();assert(has(u,"ms=3.250 actor="))
u.setvec(0x22060,100,100,3.893);u.advance(.004);u.update()
assert(has(u,"seq=3 group=vehicle dz=0.8930"))
z.advance(.005);z.update();assert(has(z,"seq=2 group=no_vehicle") and #z.writes==0)
for i=1,200 do u.update() end
assert(not has(u,"seq=49 "))
assert(has(r,"local_est=unavailable"))
local axes={[0]=1,0,0,0,0,1,0,0,0,0,1,0}
local g=run({axes=axes});g.setvec(0x22060,101,100,3);g.lethal();g.commit()
assert(has(g,"local_est=(1.000,0.000,1.000)"))
axes[0],axes[1],axes[4],axes[5]=0,1,-1,0
g.setvec(0x22060,103,101,3);g.setvec(0x32060,103,100,2);g.advance(.05);g.update()
assert(g.logs[#g.logs]:find("seat_delta=(0.000,0.000,0.000)",1,true))
axes[0]=1;g.advance(.05);g.update()
assert(g.logs[#g.logs]:find("local_est=unavailable",1,true) and #g.writes==0)
local q=run({})
local function fire(a) q.hooks[BASE+a](q.c) end
local rag,wrap,inst,body,arr,map=0x71000,0x72000,0x73000,0x74000,0x75000,0x76000
local f=q.fake
q.lethal();q.commit()
q.c.ecx=rag;q.c.esi=pawn
f[pawn+0x164]=wrap;f[wrap+44]=rag;f[rag+72]=inst;f[inst+32]=map;f[inst+8]=arr
f[inst+12]=16;f[map]=0;f[arr]=body;f[body+44]=9
q.setvec(body+0x110,100,100,4);q.setvec(body+0x1a0,1,2,3)
f[sp]=BASE+0x5476af;f[sp+4]=0
fire(0x4b7a70)
assert(has(q,"state_switch pawn=00020000") and has(q,"filter=00000009") and has(q,"vel=(1.000,2.000,3.000)"))
q.c.esi=rag;q.setvec(sp+32,0,0,30);fire(0x4b79cd)
f[sp+4]=8;fire(0x4b3160);f[body+44]=8;fire(0x4b7b23)
f[sp]=BASE+0x545e69;f[sp+8]=sp+32;f[sp+12]=1;fire(0x4b3c50)
f[sp+4]=body;fire(0x4b3420);fire(0xe394d);fire(0xe3bc8)
assert(has(q,"vector=(0.000,0.000,30.000)") and has(q,"requested=00000008") and has(q,"caller=00545E69 bone=8 scaled=1"))
f[map]=16;fire(0x4b7b23);assert(has(q,"body=unavailable"))
q.advance(2);fire(0x4b3420);assert(has(q,"post_input pawn=00000000"))
assert(not has(q,"DISABLED") and #q.writes==0)
local function simulate(opts,edit,expect)
    local t=run(opts or {})
    local a=t.fake
    if opts and opts.foot then t.c.eax=0 end
    t.lethal();t.commit()
    t.c.ecx=rag;t.c.esi=pawn
    a[pawn+0x164]=wrap;a[wrap+44]=rag
    a[sp]=BASE+0x5476af;a[sp+4]=0
    t.hooks[BASE+0x4b7a70](t.c)
    t.c.eax=16;t.c.ebx=pawn
    local dest=sp+28
    a[dest-4]=789;a[dest+12]=456
    if edit then edit(t) end
    for pass=1,2 do
        if opts and opts.wrong then t.setvec(dest,1,2,3) else t.setvec(dest,-15.933,-13.235,21.702) end
        t.hooks[BASE+0xce0390](t.c)
        if expect then
            assert(t.writes[pass]==dest and a[dest]==0 and a[dest+4]==0 and a[dest+8]==0,table.concat(t.logs,"|"))
        else assert(#t.writes==0 and a[dest]~=0) end
        assert(a[dest-4]==789 and a[dest+12]==456)
    end
    if expect then assert(has(t,"pass=2")) end
    assert(not has(t,"DISABLED probe"))
end
simulate({},nil,true)
simulate({foot=true})
simulate({wrong=true})
simulate({readonly=true})
simulate({short=true})
simulate({bad=BASE+0x4b3160})
simulate({refused=BASE+0x4b3420})
simulate({},function(t)t.advance(.51)end)
simulate({},function(t)t.c.eax=15 end)
simulate({},function(t)t.fake[0x22008]=88 end)
simulate({},function(t)t.fake[0x32008]=99 end)
simulate({},function(t)t.fake[wrap+44]=rag+4 end)
simulate({},function(t)t.fake[0x32060]=800 end)
simulate({},function(t)t.c.ebx=0 end)
print("PASS 0.32: both passes, bounds, prior regression suite and 13 guard cases")









local function chassis(second,invalid)
    local t=run({})
    local a=t.fake
    t.lethal();t.commit()
    t.c.ecx=rag;t.c.esi=pawn
    a[pawn+0x164]=wrap;a[wrap+44]=rag
    a[rag+72]=inst;a[inst+32]=map;a[inst+8]=arr;a[inst+12]=16;a[map]=0;a[arr]=body;a[body+44]=0x18a0009
    t.setvec(body+0x110,100,100,3);t.setvec(body+0x1a0,0,0,0)
    a[sp]=BASE+0x5476af;a[sp+4]=0
    t.hooks[BASE+0x4b7a70](t.c)
    local list,obj,engine,vt,b,w,m=0x80000,0x81000,0x82000,0x83000,0x84000,0x85000,0x86000
    a[sp+0x58]=pawn;a[sp+0x28]=list;a[list]=obj;a[obj]=BASE+0xe65b58
    a[obj+44]=engine;a[engine]=vt;a[engine+128]=212
    a[vt+0x54]=BASE+(second and 0x4b1630 or 0x4ae1a0)
    if second then a[engine+0xb0]=0x87000;a[0x87008]=b else a[engine+0x10c]=b end
    a[b+44]=invalid and 3 or 0x1a80003;a[b+8]=w;a[w+0x70]=m;a[m]=BASE+0xe67944
    a[m+0x40]=second and 256 or 0;a[m+0x54]=second and 8 or 0
    t.setvec(b+0x110,100,100,2);t.setvec(b+0x1a0,5,6,7);t.setvec(b+0x1b0,0,0,1)
    t.c.eax=212
    t.hooks[BASE+0xce0261](t.c)
    a[sp+4]=0x1a80008;t.hooks[BASE+0x4b3160](t.c)
    assert(not has(t,"DISABLED") and #t.writes==0)
    if invalid then assert(has(t,"unverified") and has(t,"same_chassis_group=unknown"))
    else
        assert(has(t,"same_chassis_group=true") and has(t,"vel=(5.000,6.000,7.000)") and has(t,second and "pair_with_8=1/1" or "pair_with_8=0/0"),table.concat(t.logs,"|"))
    end
end
chassis(false,false)
chassis(true,false)
chassis(true,true)
simulate({bad=BASE+0xce0261})
print("PASS chassis paths, matrix, mismatched filter, signature fallback")

-- Replay the jeep layout with native vtable entries from the actual DLL.
local function jeep(opt)
    local t=run({readonly=opt.readonly,axes={[0]=1,0,0,0,0,1,0,0,0,0,1,0}})
    local a=t.fake
    local function firehook(k) t.hooks[BASE+k](t.c) end
    if opt.foot then t.c.eax=0 end
    if opt.fleet then
        local p=opt.gun[0]
        t.setvec(0x22060,100-p[2],100+p[1],2+p[3])
    end
    t.lethal();t.commit()
    t.c.ecx=rag;t.c.esi=pawn
    a[pawn+0x164]=wrap;a[wrap+44]=rag
    a[rag+72]=inst;a[inst+32]=map;a[inst+8]=arr;a[inst+12]=16;a[map]=0;a[arr]=body;a[body+44]=0x1820009
    t.setvec(body+0x110,100,100,3);t.setvec(body+0x1a0,0,0,0)
    a[sp]=BASE+0x5476af;a[sp+4]=0
    firehook(0x4b7a70)
    local list,obj,engine,b,w,m=0x80000,0x81000,0x82000,0x84000,0x85000,0x86000
    local typ=opt.typ or 0xe67000
    local function data(rva) return string.unpack("<I4",image,rva-5120+1) end
    assert(data(0xe659b0+0x74)==BASE+0x48f160 and data(0xe659b0+0x78)==BASE+0x48f170)
    a[sp+0x58]=pawn;a[sp+0x28]=list;a[sp+0x2c]=1;a[list]=obj;a[obj]=BASE+0xe659b0
    a[obj+0x30]=engine;a[engine]=BASE+typ;a[engine+0x70]=212;a[engine+0x68]=b
    a[BASE+typ+0x88]=data(typ+0x88);a[BASE+typ+0x8c]=data(typ+0x8c)
    local layer=opt.layer or 2
    a[engine+0x7c]=layer;a[b+44]=0x1a80000+layer
    a[b+8]=w;a[w+0x70]=m;a[m]=BASE+0xe67944
    a[m+0x34+layer*4]=opt.block and 0 or 256;a[m+0x54]=opt.reverse and 0 or 2^layer
    a[body+8]=opt.world and w+4 or w;a[body+44]=8
    t.setvec(b+0x110,100,100,2);t.setvec(b+0x1a0,5,6,7);t.setvec(b+0x1b0,0,0,1)
    for i=1,15 do a[arr+4*i]=0x90000+i*1024;a[a[arr+4*i]+44]=8 end
    a[inst+44]=0xa0000;a[0xa0010]=16
    for i=0,15 do
        a[map+4*i]=opt.permute and (i*7)%16 or i
        local bone=a[arr+4*i]
        a[bone+8]=opt.world and w+4 or w
        a[bone+0x9c]=0;a[bone+0xa4]=0
        t.setvec(bone+0x110,100,100,3)
        t.setvec(bone+0x1a0,i,0,0)
        t.setvec(bone+0x1b0,0,3,4)
    end
    a[body+0x9c]=1;a[body+0x98]=0xb0000;a[0xb0000]=0xc0000
    a[0xc0014]=body;a[0xc0018]=a[arr+4*a[map+28]]
    if opt.duplicate then a[map+12]=0 end
    if opt.badworld then a[a[arr+4]+8]=w+4 end
    if opt.badmap then a[map+12]=16 end
    a[0xc000c]=0xc2000;a[0xc2000]=BASE+0xe00000
    a[body+0xa4]=2;a[body+0xa0]=0xc3000
    a[0xc3000]=0xc4000;a[0xc3004]=0xc5000
    a[0xc400c]=0xc6000;a[0xc500c]=0xc6000
    a[0xc6000]=BASE+0xefb750
    a[0xc4014]=b;a[0xc4018]=body
    a[0xc5014]=a[arr+4*a[map+60]];a[0xc5018]=body
    local added=0
    if opt.drive then
        t.setvec(b+0x130,100,100,2)
        t.setvec(b+0x1a0,opt.fast and 32 or 3,-2,0)
        t.setvec(b+0x1b0,0,0,1)
        for j=0,15 do
            local bodyptr=a[arr+4*j]
            a[bodyptr+0xd0]=BASE+0xef9d8c
            a[BASE+0xef9d8c+0x48]=data(0xef9d8c+0x48)
            t.setvec(bodyptr+0x130,101,100,3)
            t.setvec(bodyptr+0x1a0,0,0,0)
            t.setvec(bodyptr+0x194,0,0,1/(j+1))
        end
        if opt.badmass then a[body+0x19c]=0 end
        if opt.moving then t.setvec(body+0x1a0,1,0,0) end
        if opt.badclass then a[BASE+0xef9d8c+0x48]=0 end
    end
    if opt.stair then
        local mgr,flag=0x141000,0x151000
        t.c.edi=mgr;a[sp]=BASE+0x49d556;a[sp+0x44]=BASE+0x49d804
        t.setvec(mgr+0x194,0,.016,4)
        a[BASE+0x16063b4]=flag;a[flag+4]=0
        a[rag+0xec]=0;a[sp+4]=.004
        t.setvec(w+16,0,0,-9.81)
        for i=0,15 do
            local bone=a[arr+4*i]
            t.setvec(bone+0x1a0,.25,.10,-.01);t.setvec(bone+0x1b0,0,0,0)
        end
        t.setvec(b+0x1a0,0,0,0);t.setvec(b+0x1b0,0,0,0)
        a[b+0x19c]=1
        local function batch()
            for i=1,10 do t.advance(.016);firehook(0x4b4d60) end
            assert(not has(t,"DISABLED"),table.concat(t.logs,"|"):sub(-350))
        end
        if opt.wet then
            assert(has(t,"WATER27 grid_signature=true"))
            a[BASE+0x1607b9c]=0x160000;a[BASE+0xf95cac]=4096;a[BASE+0xf95cb0]=4096
            a[0x160008]=64;a[0x160020]=0x170000;a[0x170000+65*4]=0x180000
            a[0x18002c]=3.4;a[0x180028]=0
            batch();assert(#t.writes==0)
            a[0x180028]=256;a[0x18002c]=-1000000
            batch();assert(#t.writes==0)
            a[0x18002c]=3.4
            if opt.badWater then a[a[arr+60]+0xd0]=0;batch();assert(#t.writes==0);return end
            batch()
            assert(has(t,"WATER27 wet") and a[body+0x1a8]>.1 and a[body+0x1a0]<.25)
            local n=#t.writes
            a[0x180028]=0;batch();assert(#t.writes==n)
            return
        end
        t.advance(.31)
        batch()
        assert(#t.writes==0)
        a[b+0x19c]=0
        t.setvec(body+0x1a0,.23,.1,-.33);batch();assert(#t.writes==0)
        t.setvec(body+0x1a0,.23,.1,-.01)
        batch()
        if opt.foot then
            assert(has(t,"GROUND22 grip") and a[body+0x1a0]<.16 and a[body+0x1a8]==-.01,table.concat(t.logs,"|"):sub(-430))
            local n=#t.writes
            t.setvec(a[arr+60]+0x1a0,4,0,0)
            batch();assert(#t.writes==n)
            t.advance(9);batch();assert(has(t,"reason=end") and #t.writes==n)
        else assert(#t.writes==0 and not has(t,"GROUND22 armed")) end
        return
    end
    if opt.geometry then
        local function frame(ptr)
            t.setvec(ptr+0xe0,0,1,0);t.setvec(ptr+0xf0,-1,0,0);t.setvec(ptr+0x100,0,0,1)
        end
        frame(b)
        if opt.full then
            local sizes={{.089,.334},{.07,.401},{.06,.179},{.09,.333},{.07,.396},{.06,.179},
                false,false,{.10,.04},{.057,.188},{.047,.23},{.05,.087},{.057,.188},{.047,.23},{.05,.091}}
            for i,d in ipairs(sizes) do
                if d then
                    local bone=a[arr+4*a[map+4*i]]
                    frame(bone)
                    local sh=0xe0000+256*i
                    a[bone+16]=sh
                    t.setvec(sh+16,d[1],0,0)
                    t.setvec(sh+32,-d[2]/2,0,0);t.setvec(sh+48,d[2]/2,0,0)
                    t.setvec(bone+0x110,100,100+opt.seat,2.2)
                    t.setvec(bone+0x130,100,100+opt.seat,2.2)
                    t.setvec(bone+0x1b0,0,0,0)
                end
            end
        end
        a[b+16]=0xd0000;a[0xd0034]=0xd1000;a[0xd1018]=0xd2000;a[0xd101c]=7
        for j=0,6 do a[0xd2000+16*j]=0xd3000+256*j end
        t.setvec(0xd3020,.862,1.365,.289);t.setvec(0xd3030,.135,.983,.059);a[0xd3054]=6
        t.setvec(0xd3220,.912,.715,.512);t.setvec(0xd3230,.135,.284,.91);a[0xd3254]=8
        t.setvec(0xd3520,.135,-.916,.707);a[0xd3518]=0xd4000;t.setvec(0xd4020,.862,.644,.717)
        if opt.mismatch then a[0xd3054]=10 end
        for _,idx in ipairs({0,7,8}) do
            local bone=a[arr+4*a[map+4*idx]]
            frame(bone)
            t.setvec(bone+0x110,101,100,3)
            local shape=0xe0000+idx*0x100
            a[bone+16]=shape
            t.setvec(shape+16,idx==7 and .113 or .13,0,0)
            t.setvec(shape+32,-.04,0,0);t.setvec(shape+48,.04,0,0)
        end
    end
    if opt.seat then
        t.setvec(b+0x1a0,3,-1,0)
        t.setvec(b+0x1b0,0,0,0)
        t.setvec(w+16,0,0,-9.81)
        for _,i in ipairs({0,7,8}) do
            local a1=a[arr+4*a[map+4*i]]
            t.setvec(a1+0x1b0,0,0,0)
            local height=i==0 and 2.045 or 2.25
            t.setvec(a1+0x110,100,100+opt.seat,height)
            t.setvec(a1+0x130,100,100+opt.seat,height)
        end
    end
        if opt.gun then
            for i=0,15 do
                local part=a[arr+4*a[map+4*i]]
                local pt=opt.gun[i] or {opt.seat,-1.12, i==9 and 1.5 or .65}
                for _,off in ipairs({0x110,0x130}) do
                    t.setvec(part+off,100-pt[2],100+pt[1],2+pt[3])
                end
            end
            if opt.missing then a[a[arr+4*a[map+60]]+16]=0 end
            if opt.slow then t.setvec(b+0x1a0,0,0,0) end
        end
    if opt.other then
        a[0xd101c]=2
        a[0xd3054]=17;a[0xd3154]=6
        t.setvec(0xd3020,.756,1.903,.403);t.setvec(0xd3030,-.023,-.111,.632)
        t.setvec(0xd3120,.662,.915,.152);t.setvec(0xd3130,-.023,-.465,1.211)
    end
    if opt.boat26 then
        a[obj]=BASE+0xe65b58;a[obj+44]=engine;a[engine+128]=212
        a[BASE+typ+0x54]=BASE+(opt.boat26==1 and 0x4ae1a0 or 0x4b1630)
        if opt.boat26==1 then a[engine+0x10c]=b else a[engine+0xb0]=0x87000;a[0x87008]=b end
    end
    if opt.fishing then
        a[obj]=BASE+0xe65830
        a[obj+44]=0x89000;a[0x89000]=BASE+0xe12e90
        a[BASE+0xe65830+0x74]=data(0xe65830+0x74)
        a[BASE+0xe65830+0x78]=data(0xe65830+0x78)
        a[0xd101c]=16
        for j=0,15 do a[0xd2000+16*j]=0xd3000+256*j end
        a[0xd3154]=12;a[0xd3254]=6
        t.setvec(0xd3120,.843,.859,.501);t.setvec(0xd3130,.001,2.75,.149)
        t.setvec(0xd3220,.126,1.93,.263);t.setvec(0xd3230,.8,-1.107,-.117)
    end
    if opt.fleet then
        local row=opt.fleet
        if opt.marine32 then
            a[obj]=BASE+0xe65830
            a[BASE+0xe65830+0x74]=data(0xe65830+0x74)
            a[BASE+0xe65830+0x78]=data(0xe65830+0x78)
        end
        a[0xd101c]=row[2]
        for j=0,row[2]-1 do a[0xd2000+16*j]=0x200000+j*256 end
        for _,sample in ipairs(row[3]) do
            local sh=0x200000+sample[1]*256
            t.setvec(sh+32,table.unpack(sample[3]))
            a[sh+84]=sample[2]
            if sample[2]==0 then
                a[sh+24]=sh+112;t.setvec(sh+144,table.unpack(sample[4]))
            else
                t.setvec(sh+48,table.unpack(sample[4]))
            end
        end
        if opt.bad32 then a[0x200000+row[3][1][1]*256+32]=99 end
    end
    if opt.unknown then a[obj]=BASE+0x123456 end
    local dest=sp-128
    for pass=1,2 do
        t.c.eax=212;t.c.esp=sp;t.c.ecx=rag
        firehook(0xce0261)
        if opt.unknown then assert(has(t,"unknown_wrapper obj=") and has(t,"chassis pawn=")) end
        if opt.stale then t.advance(.05) end
        a[dest]=BASE+(opt.caller and 0x4b7b23 or 0x4b36c0)
        a[dest+4]=0x1a80008;a[dest+8]=456
        a[rag+0xe4]=212;a[rag+0xd8]=a[dest+4]
        t.c.esp=dest
        firehook(0x4b3160)
        assert(a[dest+4]==0x1a80008 and a[dest+8]==456)
        for i=0,15 do
            local bone=a[arr+4*a[map+4*i]]
            if bone then
                a[bone+44]=0x1a80008
                t.c.edi=rag;t.c.esi=i;t.c.eax=bone;t.c.ebx=0x1a80008;t.c.ecx=w;t.c.esp=dest-12
                if opt.badreg then t.c.edi=rag+4 end
                firehook(0x4b3194)
                local core=opt.allow and (not opt.seat or opt.missing) and (i==0 or i==7 or i==8)
                assert(a[bone+44]==(core and 8 or 0x1a80008),table.concat(t.logs,"|"))
            end
        end
        if opt.allow then
            assert(has(t,"joints=0-7") and has(t,opt.block and "pair_with_8=0/0" or "pair_with_8=1/1"))
            assert(a[b+44]==0x1a80000+layer and a[rag+0xd8]==0x1a80008)
            t.c.esp=sp;t.c.eax=16;t.c.ebx=pawn
            t.setvec(sp+28,0,0,30)
            firehook(0xce0390)
            if opt.seat and not opt.missing then
                assert(#t.writes==pass+added and has(t,"override=false plain=0 shared=16") and has(t,"SUPPORT_ARM"),table.concat(t.logs,"|"):sub(-650))
            else assert(#t.writes==pass*4+added and t.writes[pass*4+added]==sp+28 and has(t,"override=true plain=3 shared=13 other_or_missing=0")) end
            assert(has(t,"exact=true"))
            if opt.drive then
                local fp=sp-20
                local frame=fp-fp%16-32
                for i=0,15 do
                    local j=a[map+4*i]
                    local bone=a[arr+4*j]
                    t.c.ebp=fp;t.c.esp=frame;t.c.ebx=rag;t.c.esi=bone;t.c.edi=bone+0xd0
                    a[fp+4]=BASE+(opt.bullet and 0x545e69 or 0xce03b3)
                    a[fp+8]=i;a[fp+12]=sp+28;a[fp+16]=1
                    a[frame+12]=j+1
                    t.setvec(frame+16,0,0,0);a[frame+28]=0
                    if opt.badframe then t.c.ebp=fp+4 end
                    firehook(0x4b3d04)
                    if opt.transfer and pass==1 then
                        assert(a[frame+16]==3*(j+1) and a[frame+20]==-(j+1) and a[frame+24]==0 and a[frame+28]==0,table.concat(t.logs,"|"):sub(-500))
                        assert(a[sp+28]==0 and a[frame+12]==j+1)
                        added=added+1
                        t.setvec(bone+0x1a0,a[frame+16]/(j+1),a[frame+20]/(j+1),0)
                    else assert(a[frame+16]==0 and a[frame+20]==0) end
                    if pass==2 and opt.reset then t.setvec(bone+0x1a0,0,0,0) end
                    t.c.esp=frame-8;t.c.ecx=rag
                    a[frame-8]=BASE+0x4b3d1a;a[frame-4]=bone
                    firehook(0x4b3420)
                end
            end
        else assert(#t.writes==0) end
    end
    if opt.seat then
        if opt.fleet then
            local h=t.registered[rag]
            assert(h and has(t,"plain=0 shared=16") and not has(t,"DISABLED"),table.concat(t.logs,"|"):sub(-480))
            local profile=h.q.seat.fleet
            if not opt.zone then assert(not profile);return end
            assert(profile and profile.zone==opt.zone and has(t,"FIT32 active"),opt.fleet[1]..table.concat(t.logs,"|"):sub(-300))
            t.c.ecx=rag;t.c.esp=sp;a[rag+0xec]=0;a[sp]=BASE+0x49d556;a[sp+4]=.016
            firehook(0x4b4d60)
            assert(has(t,"CONTACT32") and has(t,"RIDE pawn=") and not has(t,"DISABLED"),table.concat(t.logs,"|"):sub(-480))
            if opt.change then a[b+16]=0 else a[body+0x134]=a[body+0x134]+3.5 end
            firehook(0x4b4d60)
            assert(has(t,opt.change and "reason=shape_changed32" or "reason=clear32"))
            return
        end
        if opt.fishing then
            assert(has(t,"candidate=8e4fe89e") and has(t,"BOAT27 pawn=") and has(t,"station="..opt.fishing))
            assert(has(t,"CARRY_OK") and has(t,"verified=16") and not has(t,"CHASSIS_MISS"))
            t.c.ecx=rag;t.c.esp=sp;a[rag+0xec]=0;a[sp]=BASE+0x49d556;a[sp+4]=.016
            t.setvec(body+0x1a0,3,2.1,2.7)
            firehook(0x4b4d60)
            assert(has(t,"BOAT_STEP27") and has(t,"RIDE pawn=") and not has(t,"DISABLED"),table.concat(t.logs,"|"):sub(-480))
            assert(a[body+0x1a4]<=.1 and a[body+0x1a8]<=.73)
            a[body+0x134]=a[body+0x134]+1.6
            firehook(0x4b4d60)
            assert(has(t,"reason=clear_auto"))
            -- Simulate an actor slot being reused for the second occupant.
            -- The original verified hull remains, without an active gunner.
            assert(has(t,"KICK28 loop_signature=true"))
            t.advance(7.70)
            local physics,alternate=0x24000,0x25000
            a[physics+8]=0x26000;a[0x2600c]=0x22000;a[physics+0x164]=wrap
            a[alternate+8]=0x27000;a[0x2700c]=0x22000;a[alternate+0x164]=wrap
            a[pawn+0x164]=nil
            t.c.edi=pawn;t.c.esi=counters;t.c.esp=sp;t.c.eax=0
            a[sp+0x30]=-12;a[sp+0x2c]=-12;a[0x22008]=8
            t.setvec(0x22060,100.8,100,2)
            if opt.layer==6 then
                t.c.esi=pawn;t.c.eax=vehicle;firehook(0xce56a2)
                t.c.esi=counters;t.c.eax=0
            end
            t.lethal();t.commit()
            assert(has(t,opt.layer==6 and "group=recent_exit" or "group=no_vehicle"))
            local function mode28(component)
                t.c.esi=component or physics;t.c.ecx=rag;t.c.esp=sp;a[sp]=BASE+0x5476af;a[sp+4]=0
                firehook(0x4b7a70)
            end
            mode28()
            for i=0,15 do
                local bone=a[arr+4*i]
                local z=(i==3 or i==6) and 1.87 or i==9 and 3.28 or 2.73
                t.setvec(bone+0x130,100.8,100,z);t.setvec(bone+0x110,100.8,100,z)
                t.setvec(bone+0x1a0,.01,0,0)
            end
            local dest28=sp+0x40
            t.c.edi=physics;t.c.esi=0;t.c.ebx=16
            a[sp]=BASE+0x545e69;a[sp+4]=0;a[sp+8]=dest28;a[sp+12]=1
            t.setvec(dest28,8.823,-44.126,31.5)
            local before=#t.writes
            firehook(0x4b3c50)
            a[sp]=BASE+0xa8ba3
            local original=a[b+16]
            a[b+16]=0
            firehook(0x4b3c50)
            a[b+16]=original
            t.setvec(body+0x130,100.8,101.05,2.73)
            t.setvec(body+0x110,100.8,101.05,2.73)
            firehook(0x4b3c50)
            t.setvec(body+0x130,100.8,100,2.73)
            t.setvec(body+0x110,100.8,100,2.73)
            a[body+44]=8;firehook(0x4b3c50)
            a[body+44]=0x1a80008
            a[dest28+8]=18;firehook(0x4b3c50);a[dest28+8]=31.5
            a[sp+8]=dest28+4;firehook(0x4b3c50);a[sp+8]=dest28
            assert(#t.writes==before)
            a[rag+0xd8]=8
            t.c.edi=alternate;a[0x2700c]=0x32000
            firehook(0x4b3c50)
            a[0x2700c]=0x22000;a[alternate+0x164]=0
            firehook(0x4b3c50)
            assert(#t.writes==before)
            a[alternate+0x164]=wrap
            t.c.edi=opt.layer==6 and physics or alternate
            if opt.noHull then a[b+16]=0 end
            for i=0,15 do
                t.c.esi=i;a[sp+4]=i;firehook(0x4b3c50)
            end
            if opt.noHull then
                assert(#t.writes==before and not t.registered[rag] and not has(t,"KICK28 suppressed"))
                mode28()
                print("PASS no hull leaves impulse intact, testing independent buoyancy")
            else
            assert(#t.writes==before+1 and t.writes[before+1]==dest28 and a[dest28]==0 and a[dest28+4]==0 and a[dest28+8]==0 and has(t,"KICK28 suppressed"),table.concat(t.logs,"|"):match("KICK28 skip [^|]+") or table.concat(t.logs,"|"):sub(-460))
            mode28()
            a[sp]=BASE+0x49d556;a[sp+4]=.016
            firehook(0x4b4d60)
            assert(t.registered[rag] and t.registered[rag].frames==1 and t.registered[rag].q.standing,table.concat(t.logs,"|"):sub(-470))
            a[body+0x134]=101.3
            firehook(0x4b4d60)
            assert(not t.registered[rag])
            print("PASS confirmed standing boat handoff, guards, single impulse removal, contact and release")
            end
            a[sp]=BASE+0x49d556
            local mgr,flag=0x141000,0x151000
            t.c.edi=mgr;a[sp+0x44]=BASE+0x49d804
            t.setvec(mgr+0x194,0,.016,4)
            a[sp+4]=.004;a[BASE+0x16063b4]=flag;a[flag+4]=0
            a[BASE+0x1607b9c]=0x160000;a[BASE+0xf95cac]=4096;a[BASE+0xf95cb0]=4096
            a[0x160008]=64;a[0x160020]=0x170000;a[0x170000+65*4]=0x180000
            a[0x18002c]=2;a[0x180028]=1
            for i=0,15 do
                local bone=a[arr+4*i]
                t.setvec(bone+0x130,100,101.3,1.6)
                t.setvec(bone+0x1a0,1,0,-3)
            end
            t.advance(.016);firehook(0x4b4d60)
            assert(has(t,"WATER27 wet") and a[body+0x1a8]>-3 and a[body+0x1a0]<1)
            -- Coupled proxy: keep fixed relative offsets, conserve summed
            -- vertical momentum each step, and integrate gravity after callback.
            local z,vz,dt=2-5.088,-7.983,.016
            local mass={12,7,4,1,7,4,1,8,12,5,2,1.5,.5,2,1.5,.5}
            local surfaced
            for step=1,625 do
                t.advance(dt)
                if step==246 then t.update() end
                if step==2 or step==46 or step==55 or step==86 or step==254 then
                    mode28(step==55 and alternate or physics)
                    a[sp]=BASE+0x49d556;a[sp+4]=.004
                end
                if step==95 or step==96 then
                    local current=#t.writes
                    if step==95 then
                        a[rag+0xec]=256
                    else
                        a[physics+0x164]=0
                        mode28();a[sp]=BASE+0x49d556;a[sp+4]=.004
                    end
                    firehook(0x4b4d60)
                    assert(#t.writes==current)
                    a[rag+0xec]=0;a[physics+0x164]=wrap
                end
                t.setvec(0x22060,100,101.3,z)
                for i=0,15 do
                    local bone=a[arr+4*i]
                    local offset=(i==9 and .045 or (i==3 or i==6) and -.07 or 0)
                    t.setvec(bone+0x130,100,101.3,z+offset)
                    t.setvec(bone+0x1a0,0,0,vz)
                end
                firehook(0x4b4d60)
                local impulse,total=0,0
                for i=0,15 do
                    impulse=impulse+a[a[arr+4*i]+0x1a8]*mass[i+1]
                    total=total+mass[i+1]
                end
                vz=impulse/total-9.81*dt
                z=z+vz*dt
                if z>1.90 and not surfaced then surfaced=step*dt end
            end
            assert(surfaced and math.abs(z-2)<.05 and math.abs(vz)<.01 and has(t,"FLOAT28 refresh") and has(t,"FLOAT28 surfaced"),table.concat(t.logs,"|"):sub(-380))
            assert(has(t,"OWNER29 kick") and has(t,"OWNER29 resumed") and has(t,"FLOAT29 resumed"))
            assert(has(t,"reason=actor_id") and has(t,"reason=owner_wrapper"))
            assert(has(t,"steps=600") and has(t,"FLOAT30 pawn=") and not has(t,"DISABLED probe"))
            print(string.format("PASS split components, 5.088 m down, 5 switches and 2 transient gaps, within 10 cm in %.2fs, settled %.3fm",surfaced,z-2))
            local n=#t.writes
            if opt.layer==6 then
                a[0x2600c]=0x32000
                mode28();a[sp]=BASE+0x49d556;a[sp+4]=.004
                assert(has(t,"reason=actor_changed"))
            else
                a[0x22008]=90
            end
            t.advance(.016);firehook(0x4b4d60);assert(#t.writes==n)
            return
        end
        if opt.other then
            assert(has(t,"PROFILE23 pawn=") and has(t,"candidate=c46d0a58") and has(t,"PROFILE_POSE") and has(t,"plain=0 shared=16"))
            if opt.boat26 then assert(has(t,"kind=deck")) end
            if opt.checkSeat then assert(has(t,"kind=seat")) end
            assert(has(t,"SUPPORT_ARM") and has(t,"AUTO26 pawn=") and not has(t,"DISABLED probe"))
            t.c.ecx=rag;t.c.esp=sp;a[rag+0xec]=0;a[sp]=BASE+0x49d556;a[sp+4]=.016
            firehook(0x4b4d60)
            assert(has(t,"RIDE pawn=") and not has(t,"SLUMP23") and not has(t,"DISABLED probe"),table.concat(t.logs,"|"):sub(-750))
            a[body+0x134]=a[body+0x134]+2.5
            firehook(0x4b4d60)
            assert(has(t,"reason=clear_auto"))
            return
        end
        if opt.missing then
            assert(has(t,"PROFILE_SKIP") and not has(t,"SUPPORT_ARM") and has(t,"plain=3 shared=13"))
            return
        end
        assert(opt.slow or has(t,"CARRY_OK") and has(t,"retained=16/16"),table.concat(t.logs,"|"):sub(-500))
        t.c.ecx=rag;t.c.esp=sp;a[rag+0xec]=0
        a[sp]=BASE+0x49d555;a[sp+4]=.016
        if opt.full then
            assert(has(t,"verified=16/16 head=true"))
            local driver=opt.seat<0
            local function place(i,x,y,z)
                local bone=a[arr+4*a[map+4*i]]
                t.setvec(bone+0x110,100-y,100+x,2+z)
                t.setvec(bone+0x130,100-y,100+x,2+z)
                t.setvec(bone+0x1a0,3,-1,0)
                return bone
            end
            if opt.crash then
                a[sp]=BASE+0x49d556
                local x=opt.seat
                local y=opt.gun and -.74 or .45
                local function move(y,z,speed)
                    for i=0,15 do
                        local bone=place(i,x,y,z)
                        t.setvec(bone+0x1a0,3-speed,-1,0)
                    end
                    t.advance(.016)
                    firehook(0x4b4d60)
                    assert(not has(t,"DISABLED probe"),table.concat(t.logs,"|"):sub(-450))
                end
                move(y,.18,22)
                assert(has(t,"IMPACT21") and a[body+0x1a0]>-7)
                if opt.gun then assert(has(t,"release=impact")) end
                -- Force the logged post-impact samples past the face.
                move(opt.gun and -.166 or .912,opt.gun and .152 or .308,17)
                assert(has(t,"CROSS21") and not has(t,"SUPPORT_STOP") and a[body+0x1a0]>3)
                move(y,.18,0)
                assert(not t.registered[rag].recover)
                if not opt.gun then
                    move(.40,.70,22)
                    move(.86,.70,22)
                    assert(has(t,"HOOD21") and not has(t,"SUPPORT_STOP") and a[body+0x1a0]<-14)
                    move(1.45,.47,15)
                    assert(a[body+0x1a8]>0)
                    move(2.51,.50,15)
                    assert(has(t,"reason=clear_hood"))
                end
                return
            end
            if opt.ride then
                local mgr,flag,isl=0x141000,0x151000,0x161000
                t.c.edi=mgr;a[sp]=BASE+0x49d556;a[sp+0x44]=BASE+0x49d804
                t.setvec(mgr+0x194,0,.016,4)
                a[BASE+0x16063b4]=flag;a[flag+4]=0
                a[isl+0x24]=4*65536
                for i=0,15 do
                    local bone=a[arr+4*i]
                    a[bone+0xb8]=isl
                    a[bone+0xda]=0x8002c101
                end
                local before=#t.writes
                a[mgr+0x194]=-.012;a[sp+4]=.006
                firehook(0x4b4d60)
                assert(#t.writes==before and not has(t,"RIDE pawn="))
                a[mgr+0x194]=-.004
                firehook(0x4b4d60)
                assert(has(t,"mode=fixed") and has(t,"resets=16") and has(t,"skipped=1"),table.concat(t.logs,"|"):sub(-950))
                for i=0,15 do assert(a[a[arr+4*i]+0xda]==0x8000c000) end
                local h=assert(t.registered[rag])
                local oldsi,oldbp=t.c.esi,t.c.ebp
                t.c.esi,t.c.ebp=0x194000,sp+96
                a[t.c.esi+0x164]=0x193000;a[0x19302c]=rag;a[t.c.esi+0x180]=16
                local prev=a[body+0x130]
                local beforePose=#t.writes
                a[sp+100]=BASE+0x52171c
                firehook(0x5452a5)
                a[body+0x130]=prev+.16
                firehook(0x5452a5)
                firehook(0x5452a5)
                assert(h.bones and h.bones.calls==3 and h.bones.repeats==1 and h.bones.chassisRepeats==2)
                assert(math.abs(h.bones.lerp-.02)<1e-5 and math.abs(h.bones.raw-.16)<1e-5)
                a[sp+100]=BASE+0x1234
                firehook(0x5452a5)
                assert(h.bones.calls==3 and #t.writes==beforePose)
                local stamp=h.elapsed
                h.elapsed=1
                a[sp+100]=BASE+0x52171c
                local cx=a[b+0x110]
                a[b+0x110]=cx+.16
                t.setvec(sp+0x1c,0,0,0)
                firehook(0x5452a5)
                assert(#t.writes==beforePose+1 and t.writes[#t.writes]==sp+0x1c and math.abs(a[sp+0x1c]+.14)<.00001)
                assert(a[body+0x130]==prev+.16 and a[b+0x110]==cx+.16)
                local pa,qa=0x291000,0x293000
                a[sp+0x28]=pa;a[sp+0x34]=qa;a[sp+0x2c]=16;a[sp+0x38]=16
                for j=0,15 do
                    t.setvec(pa+12*j,0,0,0)
                    t.setvec(qa+16*j,0,0,0)
                    a[qa+16*j+12]=1
                end
                t.setvec(rag+0x1c,prev,100,2)
                t.setvec(rag+0x30,0,0,0);a[rag+0x3c]=1
                h.elapsed=.25
                local before=#t.writes
                firehook(0x5452a5)
                assert(#t.writes==before and h.pose22)
                h.frames=h.frames+1
                a[pa+180]=.32;a[qa+240]=-.6;a[qa+252]=-.8
                firehook(0x5452a5)
                assert(#t.writes==before+2 and math.abs(a[pa+180]-.04)<1e-5)
                assert(a[qa+240]>0 and math.abs(a[qa+240]^2+a[qa+252]^2-1)<1e-6)
                -- Same physical pose, native origin catches up on the next
                -- idle callback. A constant world endpoint should not jump.
                a[rag+0x1c]=prev+.16
                for j=0,15 do t.setvec(pa+12*j,(j==15 and .32 or 0)-.16,0,0) end
                firehook(0x5452a5)
                assert(math.abs(a[pa+180]+.16-.04)<1e-5 and h.bones.rebases==1)
                before=before+2
                a[qa+252]=23
                firehook(0x5452a5)
                assert(#t.writes==before+2 and not h.pose22)
                h.frames=h.frames-1
                print("PASS 16-bone export, shortest quaternion arc, invalid rotation causes zero writes")
                a[b+0x110]=cx;h.elapsed=stamp
                t.c.esi,t.c.ebp=oldsi,oldbp
                a[body+0x130]=prev
                local alt=0x181000
                local otherEntity=0x182000
                a[otherEntity+8]=5;a[otherEntity+12]=6;t.setvec(otherEntity+96,100,100,2)
                a[alt+8]=w;a[alt+44]=0x1a80008
                local peer={id='0000000600000005',pawn=0x183000,actor=otherEntity,boat=h.boat,vid=h.vid,
                    q={bodies={[0]=alt},world=w,chassis=b,shared=h.q.shared}}
                local shape=h.cache.parts[0]
                peer.cache={time=h.cache.time,tag=peer.id,parts={[0]=shape}}
                t.registered[rag+256]=peer
                local old=a[body+0x1a4]
                firehook(0x4b4d60)
                assert(a[body+0x1a4]<old and a[body+0x1a4]>=old-.4 and a[body+0x1a4]<old-.38)
                for k=before+1,#t.writes do assert(t.writes[k]~=alt+0x1a0) end
                peer.cache={time=h.cache.time,tag=peer.id,parts={},slot=2,age=1.41,pelvis={-.24,.08,.105}}
                a[body+0x1a4]=old
                firehook(0x4b4d60)
                assert(has(t,"SEAT24 pawn=") and a[body+0x1a4]<old and not has(t,"DISABLED"))
                t.advance(.06);a[body+0x1a4]=old
                firehook(0x4b4d60)
                assert(a[body+0x1a4]==old)
                t.registered[rag+256]=nil
                -- Simplified one-bone gravity and restart with the chassis
                -- advancing along its forward axis. No Havok constraints here.
                local pos,hip,z=100,100,2.045
                local maxSlip=0
                for frame=1,1300 do
                    local speed=math.max(0,math.min(2,(frame-1250)*.05))
                    t.setvec(b+0x1a0,-speed,0,0)
                    t.setvec(b+0x110,pos,100,2);t.setvec(b+0x130,pos,100,2)
                    for i=1,15 do
                        local bone=a[arr+4*i]
                        a[bone+0x110]=pos;a[bone+0x130]=pos
                        t.setvec(bone+0x1a0,-speed,0,0)
                    end
                    if frame==1 then t.setvec(body+0x1a0,0,0,0) end
                    t.setvec(body+0x110,hip,100+opt.seat,z)
                    t.setvec(body+0x130,hip,100+opt.seat,z)
                    if frame%8==0 then a[body+0xda]=0x8002c101 end
                    t.advance(.016)
                    firehook(0x4b4d60)
                    assert(a[body+0xda]==0x8000c000 or a[body+0xda]==0x8002c101)
                    pos=pos-.016*speed;hip=hip+.016*a[body+0x1a0]
                    a[body+0x1a8]=a[body+0x1a8]-.016*9.81
                    z=z+.016*a[body+0x1a8]
                    maxSlip=math.max(maxSlip,math.abs(hip-pos))
                end
                assert(maxSlip<.1 and math.abs(z-2.11)<.002 and not has(t,"SUPPORT_STOP") and not has(t,"DISABLED probe"))
                print(string.format("PASS simulated 20s rest, restart slip %.3fm, history bits, stale peer, own writes only",maxSlip))
                assert(has(t,"POSE23") and has(t,"DYNAMICS"))
                -- Stop the chassis abruptly. The hip keeps sliding forward.
                t.setvec(b+0x1a0,0,0,0)
                t.setvec(body+0x1a0,-2,0,0)
                firehook(0x4b4d60)
                assert(h.maxSlip==1 and a[body+0x1a0]<-1.95 and a[body+0x1a0]>=-2)
                -- Cross below the sill first. Recover rather than ending support.
                t.setvec(body+0x110,pos,99.14,2.035)
                t.setvec(body+0x130,pos,99.14,2.035)
                t.setvec(body+0x1a0,0,-12,0)
                firehook(0x4b4d60)
                assert(t.registered[rag] and a[body+0x1a4]>0 and has(t,"SILL21"))
                t.setvec(body+0x110,pos,99.49,2.54)
                t.setvec(body+0x130,pos,99.49,2.54)
                firehook(0x4b4d60)
                local beforeExit=#t.writes
                t.setvec(body+0x130,pos,99.05,2.52)
                firehook(0x4b4d60)
                assert(has(t,"reason=clear_side") and #t.writes==beforeExit and not t.registered[rag])
                print("PASS pose stack translation and guards, braking slip, clear-side release")
                return
            end

            if opt.gun then
                assert(has(t,"panel=turret") and has(t,"PROFILE_POSE"))
                a[sp]=BASE+0x49d556
                local n=#t.writes
                firehook(0x4b4d60)
                assert(has(t,"SUPPORT_STEP") and has(t,"SLUMP23") and #t.writes>n,table.concat(t.logs,"|"):sub(-660))
                assert(a[body+0x1a8]>0 and a[body+0x1a8]<=.016*9.81+.001)
                for frame=1,64 do
                    for j=0,15 do
                        local part=a[arr+4*j]
                        t.setvec(part+0x1a0,3,-1,0);t.setvec(part+0x1b0,0,0,0)
                    end
                    firehook(0x4b4d60)
                end
                assert(has(t,"release=fade"))
                t.setvec(body+0x1a0,3,-1,0)
                if opt.slow then t.setvec(b+0x1a0,3,-1,0) end
                if opt.slow then
                    assert(has(t,"CARRY_SKIP") and not has(t,"CARRY_OK"))
                    return
                end
                local foot=place(3,.12,-1.1,-.05)
                local palm=place(12,.12,-.62,1.32)
                local head=place(9,.18,-1.44,1.30)
                local arm=place(10,-.19,-1.02,1.2)
                local side=place(6,.87,-1.1,.18)
                local free=place(15,.12,-1.17,.8)
                firehook(0x4b4d60)
                assert(a[foot+0x1a8]>0 and a[palm+0x1a0]>3 and a[head+0x1a0]<3)
                assert(a[arm+0x1a4]>-1 and a[side+0x1a4]<-1 and a[free+0x1a8]==0)
                assert(a[body+0x1a8]==0 and a[b+0x1a0]==3 and a[b+44]==0x1a80006)
                local outer=place(10,-.34,-1.02,1.20)
                local forearm=place(14,.135,-.701,1.285)
                local tail=place(3,.13,-2.27,.1)
                firehook(0x4b4d60)
                assert(a[outer+0x1a4]<-1 and a[forearm+0x1a8]>0 and a[tail+0x1a0]<3)
                place(3,.12,-1.10,.1);place(14,.18,-1.07,.62)
                -- Unconstrained translation under gravity. Hold the other
                -- body samples within reach while the pelvis settles.
                place(9,.12,-1.1,.75);place(12,.12,-1.1,.7);place(10,.12,-1.1,.6)
                local z=opt.gun[0][3]
                for j=1,200 do
                    local vz=a[body+0x1a8]
                    place(0,opt.seat,-1.13,z)
                    a[body+0x1a8]=vz
                    firehook(0x4b4d60)
                    a[body+0x1a8]=a[body+0x1a8]-9.81*.016
                    z=z+.016*a[body+0x1a8]
                end
                assert(math.abs(z-.038)<.002 and not has(t,"SUPPORT_STOP"),tostring(z))
                place(0,.1,-2.52,.2)
                local last=#t.writes
                firehook(0x4b4d60)
                assert(has(t,"reason=outside_turret") and #t.writes==last and not has(t,"DISABLED probe"))
                return
            end
            local head=place(9,opt.seat,.61,.25)
            local hand=place(12,driver and -.72 or .93,.25,.19)
            local foot=place(3,opt.seat,.61,-.365)
            local thigh=place(1,opt.seat,.14,-.02)
            local arm=place(14,opt.seat,.73,.39)
            local free=place(15,opt.seat,.2,.55)
            a[sp]=BASE+0x49d556
            t.setvec(body+0x1a0,3-2.445,-1,0)
            firehook(0x4b4d60)
            assert(a[head+0x1a0]>3 and a[hand+0x1a4]==-1)
            assert(a[foot+0x1a8]>0 and a[thigh+0x1a8]>0 and a[arm+0x1a8]>0)
            assert(a[free+0x1a8]==0 and a[free+0x1a0]==3 and a[free+0x1a4]==-1)
            assert(a[body+0x1a0]>1.48 and a[body+0x1a0]<3)
            -- Same height at the front post must block the hand.
            place(12,driver and -.72 or .93,.73,.19)
            local calf=place(2,opt.seat,.33,-.18)
            local boot=place(6,opt.seat,.81,-.03)
            local inner=place(5,driver and -.04 or .23,.5,-.22)
            firehook(0x4b4d60)
            assert((a[hand+0x1a4]+1)*(driver and 1 or -1)>0)
            assert(a[calf+0x1a0]<3 and a[boot+0x1a8]<0)
            assert((a[inner+0x1a4]+1)*(driver and -1 or 1)>0)
            -- Centre support follows an upper body crossing the cushion gap.
            local chest=place(8,.07,.1,-.015)
            local dx=driver and 1 or -1
            place(0,driver and -.15 or .30,.20,.13)
            t.setvec(body+0x1a0,3,-1+dx*3,0)
            firehook(0x4b4d60)
            assert(a[chest+0x1a8]>.4 and (a[body+0x1a4]+1)*dx<1.5)
            local n=#t.writes
            a[free+16]=0
            firehook(0x4b4d60)
            assert(#t.writes==n and has(t,"SUPPORT_STOP") and not has(t,"DISABLED probe"))
            return
        end
        local n=#t.writes
        firehook(0x4b4d60)
        a[sp]=BASE+0x49d556;a[sp+4]=0
        firehook(0x4b4d60)
        assert(#t.writes==n)
        a[sp+4]=.016
        firehook(0x4b4d60)
        assert(#t.writes==n+1 and has(t,"SUPPORT_STEP"),table.concat(t.logs,"|"):sub(-600))
        for i=0,15 do
            local bone=a[arr+4*a[map+4*i]]
            assert(t.writes[n+1]==body+0x1a0 and a[bone+44]==0x1a80008)
            assert(math.abs(a[bone+0x1a8]-(i==0 and .016*9.81 or 0))<1e-5 and a[bone+0x1a0]==3 and a[bone+0x1a4]==-1)
        end
        assert(a[b+44]==0x1a80006 and a[b+0x1a0]==3 and a[b+0x1a4]==-1 and a[b+0x1a8]==0)
        firehook(0x4b4d60)
        assert(#t.writes==n+1)
        -- Early upward/forward excursion and yaw on a translating chassis.
        t.setvec(body+0x1a0,1,-1,2)
        t.setvec(body+0x1b0,0,0,6)
        a[body+0x1bc]=1234
        a[body+0x118]=2.12;a[body+0x138]=2.12
        firehook(0x4b4d60)
        assert(a[body+0x1a0]>1 and a[body+0x1a0]<3 and a[body+0x1a8]<2 and a[body+0x1a8]>0)
        assert(a[body+0x1b8]>0 and a[body+0x1b8]<6 and a[body+0x1bc]==1234)
        assert(t.writes[n+2]==body+0x1a0 and t.writes[n+3]==body+0x1b0)
        t.setvec(body+0x1a0,3,-1,0);t.setvec(body+0x1b0,0,0,0)
        -- Replay free fall from measured initial clearance, simple Euler gravity.
        local height=opt.leave and .0231 or .0192
        local dt=opt.leave and 1/30 or 1/120
        a[sp+4]=dt
        for j=0,15 do a[a[arr+4*j]+0x1a8]=0 end
        for step=1,100 do
            a[body+0x118]=2.045+height
            a[body+0x138]=2.045+height
            firehook(0x4b4d60)
            for j=0,15 do
                local at=a[arr+4*j]+0x1a8
                a[at]=a[at]-9.81*dt
            end
            height=height+a[body+0x1a8]*dt
            assert(height>-.00001 and height<.068)
        end
        assert(math.abs(height-.065)<.001,tostring(height))
        -- Chest penetrating alone must not lift the pelvis. Check friction
        -- and spin at sustained contact after the initial transient expired.
        local chest=a[arr+4*a[map+32]]
        a[chest+0x118]=2.011;a[chest+0x138]=2.011
        t.setvec(chest+0x1a0,3,-1,0)
        t.setvec(body+0x1a0,2,-1,0);t.setvec(body+0x1b0,0,0,3)
        firehook(0x4b4d60)
        assert(a[chest+0x1a8]-a[body+0x1a8]>.5)
        assert(a[body+0x1a0]>2 and a[body+0x1a0]<3 and a[body+0x1b8]<3)
        -- A rigidly co-rotating pelvis must retain its chassis yaw.
        t.setvec(b+0x1b0,0,0,1)
        t.setvec(body+0x1b0,0,0,1)
        t.setvec(body+0x1a0,3-opt.seat,-1,0)
        firehook(0x4b4d60)
        assert(math.abs(a[body+0x1a0]-(3-opt.seat))<1e-6 and a[body+0x1b8]==1)
        t.setvec(b+0x1b0,0,0,0)
        t.setvec(body+0x1b0,0,0,0)
        -- Last torso failing preflight must leave all velocities untouched.
        if opt.fault then
            local count=#t.writes
            a[chest+0x1b8]=100
            firehook(0x4b4d60)
            assert(#t.writes==count and has(t,"reason=spin_8"))
            return
        end
        -- Rotated chassis, +world X is rearward. Penetrate back then dash.
        for _,side in ipairs({1,-1}) do
            local offset=side==1 and .12 or -.59
            for _,idx in ipairs({0,7,8}) do
                local bone=a[arr+4*a[map+4*idx]]
                a[bone+0x110]=100+offset
                a[bone+0x130]=100+offset
            end
            for j=0,15 do t.setvec(a[arr+4*j]+0x1a0,3,-1,0) end
            firehook(0x4b4d60)
            assert((a[body+0x1a0]-3)*side<-.1)
        end
        n=#t.writes-1
        if opt.leave then a[body+0x130]=98 else a[a[arr+60]+44]=8 end
        firehook(0x4b4d60)
        assert(has(t,"SUPPORT_STOP") and #t.writes==n+1 and not has(t,"DISABLED probe"))
        return
    end
    if opt.geometry then
        assert(has(t,opt.mismatch and "candidate=unknown" or "candidate=30ad3fbf"),table.concat(t.logs,"|"):sub(1,2400))
        assert(has(t,"ms=0.00 bone=0 center=(0.000,-1.000,1.000) radius=0.1300 a=(-0.040,-1.000,1.000) b=(0.040,-1.000,1.000)"))
    end
    if opt.allow then
        t.advance(.06);t.update()
        if opt.geometry then assert(has(t,"ms=60.00 bone=8 center=") and has(t,"fit_envelope")==not opt.mismatch) end
        assert(has(t,"bone_speeds pawn="))
        if opt.drive then assert(has(t,"torso_local pawn=") and has(t,"links11=chassis,bone15")) end
        if opt.transfer then
            assert(has(t,"CARRY_OK") and has(t,"verified=16") and has(t,opt.reset and "retained=0/16" or "retained=16/16"))
        elseif opt.drive then assert(has(t,"CARRY_ABORT") or has(t,"CARRY_SKIP"))
        else assert(has(t,"0=0.00/5.00")) end
        a[body+8]=0;t.advance(.1);t.update()
        assert(has(t,"bone_stop pawn=") and #t.writes==8+added)
    end
    assert(not has(t,"DISABLED probe"))
end
for _,v in ipairs({0xe66ee0,0xe67000,0xe67108,0xe67208,0xe67390}) do jeep({typ=v,allow=true}) end
jeep({layer=3,block=true,reverse=true})
jeep({reverse=true})
jeep({world=true})
jeep({foot=true})
jeep({caller=true})
jeep({stale=true})
jeep({readonly=true})
print("PASS five jeep wrapper variants, two passes, blocked matrix, one-way, world, foot, caller, expiry, readonly")


jeep({layer=6,permute=true,allow=true})
jeep({duplicate=true})
jeep({badmap=true})
jeep({badworld=true})
jeep({badreg=true})
simulate({bad=BASE+0x4b3194})
print('PASS remapping, 3/13 split, sampling, stale body, register guards and signature')



jeep({drive=true,layer=6,allow=true,transfer=true,permute=true})
jeep({drive=true,layer=6,allow=true,transfer=true,reset=true})
for _,fault in ipairs({"fast","badmass","moving","bullet","badframe","badclass"}) do
    jeep({drive=true,layer=6,allow=true,[fault]=true})
end
simulate({bad=BASE+0x4b3d04})
print("PASS turning chassis, mass scaling, remap, one transfer, verification, reset, torso samples and guards")



jeep({geometry=true,drive=true,layer=6,allow=true,transfer=true,permute=true})
jeep({geometry=true,mismatch=true,drive=true,layer=6,allow=true,transfer=true})
print("PASS chassis signature, negative match, rotated capsule projection, later samples")


local fitCode=assert(source:match("%-%- BEGIN FIT14(.-)%-%- END FIT14"))
local gap,fit,panels=assert(load(fitCode.."\nreturn gap14,fit14,panels14"))()
local function check(a,b,r,mm)
    local d=math.huge
    for _,p in ipairs(panels) do d=math.min(d,gap(a,b,r,p)) end
    assert(math.abs(d*1000-mm)<.01,fit(a,b,r))
    print(fit(a,b,r))
end
-- Raw initial passenger pose captured by v0.13
check({.667,.028,.068},{.597,.028,.068},.1299,23.1)
check({.678,-.025,.229},{.589,-.025,.229},.1128,71.288)
check({.634,-.051,.343},{.635,-.055,.588},.13,39.618)
local p={"test",-1,1,-1,1,-1,1,.01}
assert(gap({-2,0,0},{2,0,0},.1,p)<0)
assert(math.abs(gap({0,0,1.1},{0,0,1.1},.1,p))<1e-6)
assert(gap({1.09,1.09,0},{1.09,1.09,.5},.1,p)>0)
print("PASS boundary, tangent, edge and captured seat pose")


jeep({geometry=true,seat=-.44,drive=true,layer=6,allow=true,transfer=true})
jeep({geometry=true,seat=.63,drive=true,layer=6,allow=true,transfer=true,permute=true,leave=true})
simulate({bad=BASE+0x4b4d60})
print("PASS front seats, native filters, carry, callback write destinations, duplicate step, exit and changed filter")

jeep({geometry=true,seat=-.37,drive=true,layer=6,allow=true,transfer=true,fault=true})
print("PASS independent chest recovery, initial rise and drift damping, angular damping, W preservation and atomic preflight")

local faces=assert(source:match("(local function face16.-)local function cross16"))
local face=assert(load(faces.."\nreturn face16"))()
local function captured(a,z,expected)
    local gap=99
    for j=0,4 do
        local u={}
        for k=1,3 do u[k]=a[k]+(z[k]-a[k])*j*.25 end
        gap=math.min(gap,face(panels[2],u,.13,3,1))
    end
    print(string.format("Recorded chest contact: solver %.1f mm, logged %.1f mm",gap*1000,expected))
    assert(gap<0 and math.abs(gap*1000-expected)<8)
end
captured({-.512,.262,.128},{-.635,.087,.011},-34.2)
captured({-.246,.173,.138},{-.074,.187,-.034},-66.2)

for _,side in ipairs({-.37,.63}) do
    jeep({geometry=true,seat=side,drive=true,layer=6,allow=true,transfer=true,permute=true,full=true})
end
for _,site in ipairs({0x94c541,0x94d984,0x94d484,0x94d18c}) do assert(not r.hooks[BASE+site],"AI hook still installed") end
print("PASS 16 shapes, head/dash, hand/side, footwell, thigh, arm, free limb, sliding, stale shape")
print("PASS all four AI hooks absent")

local old={[0]={.077,-1.165,.817},[7]={.083,-1.138,.985},[8]={.092,-1.106,1.227}}
local latest={[0]={.165,-1.106,.812},[7]={.162,-1.082,.980},[8]={.159,-1.048,1.222}}
for _,pose in ipairs({old,latest}) do
    for _,slow in ipairs({false,true}) do
        jeep({seat=pose[0][1],gun=pose,full=true,geometry=true,drive=true,layer=6,allow=true,permute=true,slow=slow,transfer=not slow})
    end
end
jeep({seat=.165,gun=latest,full=true,missing=true,geometry=true,drive=true,layer=6,allow=true,transfer=true})
print("PASS turret moving/stopped, all filters, partial skeleton fallback, bed drop, rear, side, mount, release, cabin centre")

local vecdist=[[
local function dist(a,b)
    if not a or not b then return math.huge end
    return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2)
end
]]
local rear,gun,interior=assert(load(vecdist..fitCode.."\nreturn bed18,gunner18,cabin18"))()
local cblock=assert(source:match("%-%- BEGIN CATALOG18(.-)%-%- END CATALOG18"))
local catalog,identify=assert(load(vecdist..cblock.."\nreturn catalog18,match18"))()
for _,row in ipairs(catalog) do
    local kids={}
    for _,m in ipairs(row[3]) do
        kids[m[1]]={planes=m[2],half=m[3],inner=m[2]==0 and m[4],center=m[2]~=0 and m[4]}
    end
    assert(identify(row[2],kids)==row[1] and row[1]~="30ad3fbf")
    kids[row[3][1][1]].half={0,0,0}
    assert(identify(row[2],kids)=="unknown")
end
print("PASS "..#catalog.." other chassis signatures and negative matches")
for _,p in ipairs({old,latest}) do assert(gun(p[0],p[7],p[8])) end
assert(not gun({-.374,.056,.065},old[7],old[8]))
assert(not gun({.165,-1.106,.812},old[7],{.165,-1.1,.89}))
local poses={
    {{.111,-1.172,.817},{.043,-1.157,.817},.1299},
    {{.127,-1.146,.984},{.040,-1.130,.986},.1128},
    {{.088,-1.122,1.106},{.095,-1.089,1.348},.13},
    {{.199,-1.100,.812},{.130,-1.112,.813},.1299},
    {{.205,-1.074,.980},{.118,-1.091,.981},.1128},
    {{.160,-1.066,1.102},{.158,-1.030,1.343},.13}
}
local solid={"stock",-.727,.997,-1.56,-.272,-.010,1.424,.05}
local minimum=math.huge
for _,c in ipairs(poses) do
    assert(gap(c[1],c[2],c[3],solid)<0)
    for _,p in ipairs(rear) do minimum=math.min(minimum,gap(c[1],c[2],c[3],p)) end
end
assert(minimum>.05)
print(string.format("PASS six recorded torso capsules clear the turret, minimum %.1f mm",1000*minimum))
assert(gap({.115,-.047,-.012},{.115,-.047,-.012},.13,interior[7])<0)

jeep({seat=.165,gun=latest,full=true,other=true,geometry=true,drive=true,layer=6,allow=true,transfer=true})
print("PASS alternate chassis gets pose support, no jeep geometry, and releases")
-- Closest-point tests include a heavily overlapping, parallel pair and
-- separated gunner. Sparse v0.18 samples were not time-aligned.
local block=assert(source:match("%-%- BEGIN PAIR19(.-)%-%- END PAIR19"))
local math19=[[
local function sub16(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function dot13(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
]]
local shape,closest,solve,same=assert(load(math19..block.."\nreturn shape19,closest19,solve19,same19"))()
local function bone(y,m,v)
    return shape({-.1,y,.2},{.1,y,.2},.13,{0,v or 0,0},m or 1)
end
local function hit(p,q,tag,other)
    local stats={hits=0,depth=0,peak=0}
    return solve(p,{{parts={q},tag=other}},tag,.016,stats),stats
end
local l,r=bone(0,1),bone(.2,2)
local dl,st=hit(l,r,"a","b")
local dr=hit(r,l,"b","a")
assert(dl[2]<0 and dr[2]>0 and math.abs(2*dl[2]+dr[2])<1e-6 and math.abs(st.depth-.06)<1e-6)
assert(not hit(l,bone(-1.3),"a","c"))
assert(not hit(l,bone(.2,1,1),"a","b"))
assert(hit(l,bone(.265,1,-1),"a","b")[2]<0)
local cross=shape({0,-.1,.2},{0,.1,.2},.08,{0,0,0},1)
assert(hit(l,cross,"a","b")[1]<0 and hit(cross,l,"b","a")[1]>0)
local pile={}
for i=1,16 do pile[i]=bone(.08,1,-5) end
local x=solve(l,{{parts=pile,tag="b"},{parts=pile,tag="c"}},"a",.016,{depth=0,hits=0,peak=0})
assert(math.abs(x[2])<=.305)
local h={pawn=1,id="a",boat=3,vid="v",q={world=5,chassis=6,shared=7}}
local j={pawn=2,id="b",boat=3,vid="v",q={world=5,chassis=6,shared=7},cache={time=100}}
assert(same(h,j,106) and not same(h,j,146) and not same(h,h,100))
for _,k in ipairs({"boat","vid","id","pawn"}) do
    local prev=j[k];j[k]=(k=="id" or k=="pawn") and h[k] or "other"
    assert(not same(h,j,100));j[k]=prev
end
for _,k in ipairs({"world","chassis","shared"}) do
    local prev=j.q[k];j.q[k]=55;assert(not same(h,j,100));j.q[k]=prev
end
print("PASS capsule pair geometry, opposing response, mass split, early contact, pile cap, vehicle and self exclusions")
jeep({seat=-.37,full=true,geometry=true,drive=true,layer=6,allow=true,transfer=true,ride=true})

local shift=assert(load(fitCode.."\nreturn back20"))()
local lower=shift({-.4,-.14,.02})
local upper=shift({-.4,-.14,.58})
assert(upper[2]>lower[2]+.05 and face(panels[4],lower,.13,2,1)<0)
assert(face(panels[4],shift({-.4,-.30,.3}),.13,2,1)<0)
local one=hit(l,bone(.24),"a","b")
local many=solve(l,{{parts={bone(.24),bone(.24),bone(.24)},tag="b"}},"a",.016,{depth=0,hits=0,peak=0})
assert(math.abs(one[2]-many[2])<1e-6)
local sep=.104
for step=1,20 do
    local dv=hit(l,bone(sep),"a","b")
    if dv then sep=sep-2*.016*dv[2] end
end
assert(sep>.249 and sep<=.26)
print(string.format("PASS reclined back, redundant contacts, isolated pair 156 mm to %.1f mm overlap in 320 ms",1000*(.26-sep)))

jeep({seat=-.207,full=true,geometry=true,drive=true,layer=6,allow=true,transfer=true,crash=true})
jeep({seat=.165,gun=latest,full=true,geometry=true,drive=true,layer=6,allow=true,transfer=true,crash=true})
print("PASS post crash, two forced penetrations, open path over dash, hood support and release")
local sweep,brake=assert(load(assert(source:match("%-%- BEGIN SWEEP21(.-)%-%- END SWEEP21")).."\nreturn sweep21,brake21"))()
local tests=0
for _,panel in ipairs({panels[6],rear[4]}) do
    for _,dt in ipairs({.008,.0167,.033,.05}) do
        for speed=3,33,3 do
            for _,gap in ipairs({.002,.02,.1,.24}) do
                local y=panel[4]-.13-gap
                local part=bone(y,1,speed)
                local d=sweep(panel,part,nil,part.v,dt,4)
                local after=speed-brake(d,speed,dt)
                assert(after>=0 and after*dt<=gap+.00001)
                if speed*dt<gap then assert(after==speed) end
                local clear=shape({0,y,panel[7]+.20},{.1,y,panel[7]+.20},.13,part.v,1)
                assert(sweep(panel,clear,nil,part.v,dt,4)==99)
                tests=tests+1
            end
        end
    end
end
print("PASS swept wall and clear paths",tests)
local a1,a2=bone(0),bone(.1)
a1.core=true;a2.core=true;a1.fresh=true
local fast,stats=hit(a1,a2,"a","b")
a1.fresh=false
local normal=hit(a1,a2,"a","b")
assert(stats.spawn==1 and fast[2]<normal[2] and fast[2]>=-.496)
print("PASS initial overlap boost expires and remains bounded")

jeep({stair=true,foot=true,drive=true})
jeep({stair=true,drive=true})
print("PASS on-foot slow grip, dynamic support, falling, new impact, expiry and vehicle exclusion")

local rail=assert(load(assert(source:match("%-%- BEGIN RING22(.-)%-%- END RING22")).."\nreturn ring22"))()
local initial=rail({-.052,-.717,1.317},.075)
assert(initial and initial.n[3]>.9 and math.abs(initial.gap)<.02)
assert(not rail({.135,-1.075,1.192},.13))
print("PASS open door and solid posts, seat base, tunnel, dash underside, rail, rear lip and clear turret centre")
local first,second,third=bone(0),bone(.1),bone(-.15)
first.index,second.index,third.index=0,1,7
local pileStats={depth=0,hits=0,peak=0}
local dv=solve(first,{{tag="b",parts={second,third}}},"a",.016,pileStats)
assert(dv[2]<0 and math.abs(dv[2])<=.433 and pileStats.bones=="0/1")
print("PASS opposite contacts preserve bounded response to deepest overlap")

-- Replay the measured 18:57 gunner core from v0.22 in chassis space.
-- Independent masses with gravity and rail contact, no Havok joints.
local guide=assert(load(assert(source:match("%-%- BEGIN SLUMP23(.-)%-%- END SLUMP23")).."\nreturn guide23"))()
for _,dt in ipairs({1/60,1/30}) do
    local initial={[0]={.077,-1.180,.812},[8]={.080,-1.139,1.224},[11]={-.047,-.826,1.297}}
    local hits=0
    for i,start in pairs(initial) do
        local x,v,w={table.unpack(start)},{0,0,0},{0,0,0}
        for j=0,math.floor(.6/dt)-1 do
            guide(i,start,x,j*dt,dt,{0,0,-9.81},v,w)
            v[3]=v[3]-9.81*dt
            local railhit=rail(x,i==11 and .047 or .13)
            if railhit then
                local n=railhit.n
                local vn=v[1]*n[1]+v[2]*n[2]+v[3]*n[3]
                local target=railhit.gap<0 and math.min(.65,-12*railhit.gap) or -railhit.gap/dt
                local dv=math.min(4.5,math.max(0,target-vn))
                for k=1,3 do v[k]=v[k]+n[k]*dv end
                if dv>0 then hits=hits+1 end
            end
            for k=1,3 do x[k]=x[k]+dt*v[k] end
        end
        if i==0 then assert(x[3]>.68 and x[3]<.85) end
        if i==8 then assert(x[2]>-.96 and x[3]>1.14) end
        local orig={v[1],v[2],v[3]}
        guide(i,start,x,1,dt,{0,0,-9.81},v,w)
        for k=1,3 do assert(orig[k]==v[k]) end
    end
    assert(hits>0)
    print("PASS recorded pose slump, forward lean, rail contact, release at Hz",1/dt)
end
local shoe,thigh=bone(0,1,3),bone(.30,1,-3)
shoe.index=6;thigh.index=1
local dv,ss=hit(shoe,thigh,"a","b")
assert(dv and dv[2]<-.38 and ss.early==1)
local opp=hit(thigh,shoe,"b","a")
assert(math.abs(opp[2]+dv[2])<1e-6 and math.abs(dv[2])<=1.35)
assert(not hit(shoe,bone(.30,1,4),"a","b"))
local slide=bone(.30,1,-3)
slide.v[3]=30
assert(not hit(shoe,slide,"a","b"))
print("PASS fast foot/thigh approach, opposing correction, divergence and glancing pass")

local ledge,support,settle=assert(load(assert(source:match("%-%- BEGIN SUPPORT24(.-)%-%- END SUPPORT24")).."\nreturn ledge24,support24,settle24"))()
local side,clear=assert(load(assert(source:match("%-%- BEGIN SEAT24(.-)%-%- END SEAT24")).."\nreturn side24,clear24"))()
local gravity={0,0,-9.81}
local function trial(hz)
    local dt=1/hz
    -- Measured upper-spine samples in the v0.23 run at 0.50 and 0.60 s.
    local initial={.083,-1.007,1.223}
    local x={.165,-.929,1.155}
    local v,w={.436,.314,-.477},{-1.931,-.121,.129}
    local loaded,peak=0,0
    for j=0,2*hz-1 do
        local sec=.5+j*dt
        guide(8,initial,x,sec,dt,gravity,v,w)
        settle(8,sec,dt,v,w,0)
        if support(ledge(x,.13),v,w,gravity,dt,0)>0 then loaded=loaded+dt end
        v[3]=v[3]-9.81*dt
        for k=1,3 do x[k]=x[k]+v[k]*dt end
        peak=math.max(peak,x[3])
    end
    print(string.format("Chest proxy %d Hz, peak %.3f, final %.3f, loaded %.2fs",hz,peak,x[3],loaded))
    assert(loaded>1.3 and peak<=1.21 and x[3]>1.17)
    assert(not ledge({.135,-1.075,1.19},.13) and not ledge({.135,-.85,.88},.13))
    local shove={0,-4,2}
    settle(8,.72,dt,shove,w,0)
    assert(support(0,shove,w,gravity,dt,1)==0 and shove[2]==-4 and shove[3]==2)
    -- Bounded dissipation permits a later lateral hit to break contact.
    v={3,0,0}
    for j=1,hz do
        support(ledge(x,.13),v,w,gravity,dt,1)
        v[3]=v[3]-9.81*dt
        for k=1,3 do x[k]=x[k]+dt*v[k] end
    end
    assert(not ledge(x,.13) and x[1]>.6)
    -- Use the measured 1.0s upper spine velocity as a sign check.
    local late={.878,-.723,-1.385}
    settle(8,.74,dt,late,w,0)
    assert(late[2]>-.723 and late[2]<0 and late[3]==-1.385)
    local p1={-.459,.338,.062}
    local p2={-.304,.034,.064}
    local old={tag="A",slot=2,pelvis=p1}
    local new={tag="B",slot=2,pelvis=p2}
    assert(not side(3,p1,"A",{new}))
    local va,vb={0,0,0},{0,0,0}
    for i=0,hz-1 do
        local da,_,dx=side(2,p1,"A",{new})
        local db=side(2,p2,"B",{old})
        assert(da==-1 and db==1)
        va[1]=va[1]*math.exp(-dt*12.8);vb[1]=vb[1]*math.exp(-dt*12.8)
        clear(0,2,p1,p1,va,w,1.41+i*dt,dt,0,da,dx,i*dt)
        clear(0,2,p2,p2,vb,w,i*dt,dt,0,db,dx,1.41+i*dt)
        p1[1]=p1[1]+va[1]*dt;p2[1]=p2[1]+vb[1]*dt
    end
    print(string.format("Same-seat pelvis proxy %d Hz, 155 mm to %.1f mm",hz,1000*(p2[1]-p1[1])))
    assert(p2[1]-p1[1]>.30 and p1[1]>-.60 and p2[1]<-.1)
    local idle={0,0,0}
    clear(0,2,p1,p1,idle,w,2,dt,0,-1,.1,2)
    clear(8,3,p1,{-.35,0,.4},idle,w,.3,dt,0)
    assert(idle[1]==0)
    clear(8,2,p1,{-.35,0,.4},idle,w,.3,dt,0)
    assert(idle[1]<0)
end
trial(30);trial(60);trial(120)
local rotating=shape({-.2,0,0},{.2,0,0},.06,{0,0,0},1)
local other=shape({.2,.119,0},{.2,.119,0},.06,{0,0,0},1)
rotating.spin={0,0,5}
local spinHit=hit(rotating,other,"a","b")
local spinOther=hit(other,rotating,"b","a")
assert(spinHit[2]<0 and math.abs(spinOther[2]+spinHit[2])<1e-6)
rotating.spin[3]=-5
assert(not hit(rotating,other,"a","b"))
print("PASS rotating limb closing and separating, off-centre response and opposite corrections")

do
local fore,bearing,wheel,rim=assert(load(assert(source:match("%-%- BEGIN GEOMETRY25(.-)%-%- END GEOMETRY25")).."\nreturn fore25,bearing25,wheel25,rim25"))()
local direction=assert(load(assert(source:match("%-%- BEGIN SLUMP23(.-)%-%- END SLUMP23")).."\nreturn aim25"))()
local aim=direction({[12]={-.016,-.743,1.449},[15]={.019,-.619,1.429}})
assert(aim[1]<-.30 and aim[2]>.90)
assert(not fore({.135,-1.075,1.28},.047))
assert(not fore({.135,-.701,1.17},.047))
assert(not wheel({-.370,.466,.488},.05) and not wheel({.63,.47,.50},.1))
local left=wheel({-.611,.415,.488},.05)
local right=wheel({-.131,.417,.487},.05)
assert(left and right and left.gap<0 and right.gap<0)
local normal={0,2,0}
assert(rim(left,normal,{0,0,-9.81},.016,0)==0)
assert(rim(left,normal,{0,0,-9.81},.016,1)>0 and normal[2]<2)
local function skull(x,v,id,turn)
    local p=shape({x,0,.43},{x,0,.47},id==9 and .1 or .13,{v,0,0},1)
    p.index=id;p.turn=turn;p.hipX=x<0 and -.755 or .452
    return p
end
for _,hz in ipairs({30,60,120}) do
    local dt=1/hz
    local x,v,w,h={.18,-.654,1.325},{0,-.19,0},{0,0,0},{}
    for i=1,hz*2 do
        bearing(h,14,fore(x,.047),v,w,{0,0,-9.81},dt,0)
        v[3]=v[3]-9.81*dt
        for j=1,3 do x[j]=x[j]+v[j]*dt end
    end
    assert(h.rightArm and h.rightArm>1.7 and x[3]>1.27)
    local kick={3,-2,2}
    bearing(h,14,fore(x,.047),kick,w,{0,0,-9.81},dt,1)
    assert(kick[1]==3 and kick[2]==-2 and kick[3]==2)
    local function resolve(i,j,half)
        local x=half
        for frame=1,math.floor(.4/dt) do
            local p,q=skull(-x,0,i,.55),skull(x,0,j,.55)
            local stats={hits=0,peak=0,depth=0}
            local dv=solve(p,{{parts={q},tag="b"}},"a",dt,stats)
            if dv then
                assert(dv[1]<0 and math.abs(dv[1])<=.821)
                x=x-dt*dv[1]
            end
        end
        return x
    end
    local half=resolve(9,9,.0144)
    local mixed=resolve(9,8,.04)
    local torso=resolve(8,8,.055)
    assert(half>.095 and mixed>.11 and torso>.123)
    print(string.format("PASS %d Hz forearm held %.2fs, isolated 171.2mm head overlap to %.2fmm",hz,h.rightArm,1000*(.2-2*half)))
end
local a,b=skull(-.11,-1,9,1),skull(.11,1,9,1)
assert(not hit(a,b,"a","b"))
print("PASS turret orientation, open centre, freely separating heads, dashboard wheel rim and opening")
end

do
    local torso={.159,-.979,1.128}
    local gap=ledge(torso,.13)
    assert(gap and gap<0 and not ledge({.135,-1.075,1.128},.13))
    local speed={.04,-.16,-.08}
    assert(support(gap,speed,{0,0,0},{0,0,-9.81},1/60,0)>0 and speed[2]>-.16)
    local upper=assert(load(assert(source:match("(local function neck25.-)%-%- BEGIN CONTACT26")).."\nreturn neck25"))()
    local v,w={0,0,0},{1,2,3}
    upper({neck={-1,0,0},neckDv=.84},8,v,w,1/60)
    assert(v[1]<0 and v[1]>=-.21 and w[3]<3)
    print("PASS v0.24 measured chest point and bounded spine sharing")
end

local standing26={[0]=latest[0],[7]=latest[7],[8]=latest[8],[3]={.07,-1.13,.02},[6]={.26,-1.1,.02}}
for boat=1,2 do
    jeep({seat=.165,gun=standing26,full=true,other=true,geometry=true,drive=true,layer=3,allow=true,transfer=true,boat26=boat,block=true,reverse=true})
end
print("PASS two alternate layer 3 wrappers with blocked hull contact, standing deck and release")
jeep({seat=-.37,checkSeat=true,full=true,other=true,geometry=true,drive=true,layer=2,allow=true,transfer=true})
print("PASS non-jeep seated support")

do
local contact=assert(load("local function clamp19(x) return math.max(0,math.min(1,x)) end "..
    source:match("(local function resist16.-)%-%- BEGIN PAIR19")..
    source:match("(local function neck25.-)%-%- BEGIN CONTACT26")..
    source:match("%-%- BEGIN CONTACT26(.-)%-%- END CONTACT26").." return contacts26"))()
for _,rate in ipairs({30,60,120}) do
    for _,deck in ipairs({true,false}) do
        local s={x=0,y=1,p={0,0,.8},span=1,deck=deck,height=.4,floor=0}
        local part={a={0,0,.66},d={0,0,0},r=.13,v={0,0,0}}
        local dt=1/rate
        for step=1,2*rate do
            local v=contact(s,0,part,{0,0,0},nil,dt,{0,0,-9.81},0,step*dt,{})
            v[3]=v[3]-9.81*dt
            part.v=v
            part.a[3]=part.a[3]+v[3]*dt
        end
        assert(math.abs(part.a[3]-(deck and .13 or .53))<.003,part.a[3])
    end
end
local boat={fishing=true,marine=true,deck=true,x=0,y=1,p={0,.79,.747},floor=-.10}
local function predict(x,y,z,v)
    return contact(boat,8,{a={x,y,z},d={0,0,0},r=.13,v=v},{0,0,0},nil,1/60,{0,0,-9.81},0,1,{})
end
assert(predict(0,.8,-.074,{0,0,0})[3]>.15)
assert(predict(.725,.8,.14,{1,0,0})[1]<=0)
assert(predict(.70,.8,.85,{1,0,0})[1]>.95)
assert(predict(0,1.51,1.568,{0,0,0})[3]>.15)
assert(predict(0,1.28,.98,{0,1,0})[2]<=0)
assert(predict(-.71,.8,.14,{-1,0,0})[1]>=0)
assert(predict(.865,.4,.313,{0,0,-1})[3]>.15)
assert(predict(-.865,.4,.313,{0,0,-1})[3]>.15)
assert(predict(.63,-.72,.258,{0,0,-1})[3]>.15)
assert(predict(-.63,-.72,.269,{0,0,-1})[3]>.15)
assert(predict(.67,-.72,.50,{1,0,0})[1]<=0)
assert(predict(.39,-.72,.03,{1,0,0})[1]<=0)
assert(predict(0,.8,.03,{0,0,-1})[3]<-.95)
assert(predict(0,-.65,-.074,{0,0,-1})[3]>.15)
for _,hz in ipairs({30,60,120}) do
    for _,q in ipairs({{0,.80,-.192},{0,1.12,-.192+.077*.25},{.62,-.72,.14},{-.63,-.75,.151},{.865,.4,.195},{-.865,.4,.195}}) do
        local dt=1/hz
        local z=q[3]+.21
        local v={0,0,0}
        for frame=1,hz*2 do
            v=contact(boat,8,{a={q[1],q[2],z},d={0,0,0},r=.13,v=v},{0,0,0},nil,dt,{0,0,-9.81},0,1,{})
            v[3]=v[3]-9.81*dt
            z=z+v[3]*dt
        end
        assert(math.abs(z-q[3]-.118)<.003,table.concat(q,",").." z="..z)
    end
end
local stats={}
local v,w=contact(boat,11,{a={.65,.4,.23},d={.23,0,0},len=.0529,r=.047,v={0,0,-1}},{0,0,0},nil,1/60,{0,0,-9.81},0,1,stats)
assert(stats.starboard31 and w[2]<0 and v[3]>-.99)
print("PASS shared helm, port bench, angled backrest, low inclined hull, rail edges and rotating arm, 30/60/120 Hz")
print("PASS gravity settling on deck and cushion at 30/60/120 Hz")
end

do
    for _,seat in ipairs({{"bow_gunner",-.060,.792,.747,-.037},{"bow_gunner",-.462,.895,.753,-.039},{"deck",-.60,.895,.753,-.039},{"helm",.635,-.75,.625,-.10},{"helm",.621,-.749,.197,-.194}}) do
        local name,x,y,z,foot=table.unpack(seat)
        local p={}
        for k=0,15 do p[k]={x,y,z} end
        p[3]={x-.1,y+.08,foot};p[6]={x+.1,y+.08,foot}
        p[7]={x,y,z+.18};p[8]={x,y,z+.38};p[9]={x,y,z+.59}
        if name=="bow_gunner" then
            jeep({typ=0xe67208,seat=x,gun=p,full=true,geometry=true,drive=true,layer=6,allow=true,transfer=true,fishing=name,noHull=true})
        end
        for _,layer in ipairs({3,6}) do
            jeep({typ=0xe67208,seat=x,gun=p,full=true,geometry=true,drive=true,layer=layer,block=layer==3,reverse=layer==3,allow=true,transfer=true,fishing=name})
        end
    end
    print("PASS fishing boat +30, both stations, carry, early velocity limits and release")
    jeep({stair=true,foot=true,drive=true,wet=true})
    jeep({stair=true,foot=true,drive=true,wet=true,badWater=true})
    print("PASS water grid flags, no-water sentinel, all-body validation, drag, lift and drying")
end
do
local cat=assert(load(source:match("%-%- BEGIN CATALOG18(.-)%-%- END CATALOG18").." return catalog18"))()
local measured={[0]={-0.415,0.004,0.466},[1]={-0.555,0.204,0.534},[2]={-0.596,0.611,0.448},[3]={-0.594,0.898,0.364},[4]={-0.286,0.191,0.525},[5]={-0.281,0.600,0.437},[6]={-0.279,0.875,0.385},[7]={-0.420,-0.046,0.630},[8]={-0.434,-0.103,0.860},[9]={-0.445,-0.083,1.206},[10]={-0.647,-0.003,0.926},[11]={-0.624,0.233,0.944},[12]={-0.563,0.423,1.013},[13]={-0.221,-0.033,0.930},[14]={-0.193,0.213,0.905},[15]={-0.196,0.425,0.938}}
local n=0
local function replay(id,x,y,z,zone,options)
    local opt=options or {}
    local pose=opt.live and measured or {}
    if not opt.live then
        local stand=zone=="bed" or zone=="midships" or zone=="bridge"
        for i=0,15 do pose[i]={x,y,z} end
        pose[3]={x-.1,y+(stand and .03 or .61),z-(stand and .78 or .25)}
        pose[6]={x+.1,y+(stand and .05 or .58),z-(stand and .78 or .24)}
        pose[7]={x,y,z+.19};pose[8]={x,y,z+.36};pose[9]={x,y,z+.68}
    end
    local found=false
    for _,row in ipairs(cat) do
        if id==row[1] then
            found=true
            jeep({fleet=row,typ=0xe67208,seat=x,gun=pose,full=true,geometry=true,drive=true,
                layer=6,allow=true,transfer=true,zone=zone,marine32=opt.boat,bad32=opt.bad,change=opt.change})
            n=n+1
        end
    end
    assert(found)
end
replay("18395c65,25ef3579",-.415,.004,.466,"front",{live=true})
replay("18395c65,25ef3579",.415,-.89,.47,"rear",{change=true})
replay("18395c65,25ef3579",-.415,.004,.466,nil,{live=true,bad=true})
replay("c46d0a58",-.32,-.23,.57,"front")
replay("c46d0a58",-.32,-.23,.57,nil,{boat=true})
replay("c46d0a58",.83,-.23,.57,nil)
for _,id in ipairs({"939c6fc9","cd67b2d8"}) do
    replay(id,.39,-.37,.90,"front")
    replay(id,-.39,-1.06,.90,"rear")
end
for _,id in ipairs({"e2c808d2","3416ff86"}) do replay(id,-.46,.02,1.61,"front") end
replay("e2c808d2",.25,-1.23,2.12,"bed")
replay("96432d64",.55,.01,.08,"front")
replay("96432d64",.16,-1.10,.81,"bed")
replay("dccb4871",.01,-.52,.51,"front")
replay("9c5ad0a",.65,.9,.20,"midships",{boat=true})
replay("9c5ad0a",.05,-1.66,.49,"bridge",{boat=true})
print("PASS "..n.." v0.32 callback cases incl live four-door pose, both open-body variants, changed shape, bad signature and rejected family")
end

do
local fleet=assert(load("local function clamp19(v) return math.max(0,math.min(1,v)) end "..
    source:match("(local function resist16.-)%-%- BEGIN PAIR19")..
    source:match("(local function neck25.-)%-%- BEGIN CONTACT26")..
    source:match("(local function box31.-)local function boat31")..
    source:match("%-%- BEGIN FLEET32(.-)%-%- END FLEET32")..
    source:match("%-%- BEGIN CONTACT32(.-)%-%- END CONTACT32").."return fleet32"))()
local pose={[0]={-0.415,0.004,0.466},[1]={-0.555,0.204,0.534},[2]={-0.596,0.611,0.448},[3]={-0.594,0.898,0.364},[4]={-0.286,0.191,0.525},[5]={-0.281,0.600,0.437},[6]={-0.279,0.875,0.385},[7]={-0.420,-0.046,0.630},[8]={-0.434,-0.103,0.860},[9]={-0.445,-0.083,1.206},[10]={-0.647,-0.003,0.926},[11]={-0.624,0.233,0.944},[12]={-0.563,0.423,1.013},[13]={-0.221,-0.033,0.930},[14]={-0.193,0.213,0.905},[15]={-0.196,0.425,0.938}}
local seat={p=pose[0],height=.324,floor=.126}
seat.fleet=assert(fleet.build("18395c65,25ef3579",seat,false,{-.436,.886,.375},pose[9]))
local function test(s,p,v,n,dt,rate)
    local hit=s.fleet
    for k=1,n do
        local part={a=p,d={0,0,0},lo={p[1]-.13,p[2]-.13,p[3]-.13},hi={p[1]+.13,p[2]+.13,p[3]+.13},len=0,v=v,r=.13}
        v=fleet.contact(s,0,part,{0,0,0},nil,dt,{0,0,-rate},0,.65,{})
        v[3]=v[3]-rate*dt
        for j=1,3 do p[j]=p[j]+v[j]*dt end
    end
    return p
end
for _,hz in ipairs({30,60,120}) do
    local dt=1/hz
    local pelvis=test(seat,{-.415,.004,.466},{0,0,0},hz*2,dt,9.81)
    assert(math.abs(pelvis[3]-.445)<.002)
    local chest=test(seat,{-.415,.004,.620},{0,3.1,0},hz,dt,0)
    assert(chest[2]>.50 and chest[2]<.625,chest[2])
    local hip=test(seat,{-.415,.004,.466},{-2,0,0},hz,dt,0)
    assert(hip[1]>-.75 and hip[1]<-.67,hip[1])
    local foot=test(seat,{-.415,.90,.27},{0,2.1,0},hz,dt,0)
    assert(foot[2]<1 and foot[2]>.94,foot[2])
    local shoulder=test(seat,{-.415,.004,.86},{-2,0,0},hz,dt,0)
    assert(fleet.outside(seat.fleet,shoulder))
    local bed={p={.4,-1.8,2.15},floor=1.285,deck=true}
    bed.fleet=assert(fleet.build("e2c808d2",bed,false))
    local hip2=test(bed,{.4,-1.8,1.54},{0,0,0},hz*2,dt,9.81)
    assert(math.abs(hip2[3]-1.405)<.003)
    local tail=test(bed,{.4,-5.4,1.6},{0,-2,0},hz,dt,0)
    assert(fleet.outside(bed.fleet,tail))
    print(string.format("PASS %d Hz four-door cushion %.3f, dashboard stop y=%.3f, footwell %.3f, sill, open side and cargo release",hz,pelvis[3],chest[2],foot[2]))
end
end

source=source:gsub("1600,64,4","0,64,4"):gsub("local nativeCount=0","local nativeCount=640")
jeep({unknown=true})
print("PASS diagnostics under exhausted log budgets")


do
    local body=source:match("(function water27.force.-)function water27.step")
    local force=assert(load("local water27={} local core={[0]=true} local function clamp19(x) return math.max(0,math.min(1,x)) end "..body.." return water27.force"))()
    for _,rate in ipairs({30,60,120}) do
        local z,v,dt=1,{3,0,-1},1/rate
        local lowest=z
        for frame=1,10*rate do
            v=force(0,z,0,v,{0,0,0},dt,9.81) or v
            v[3]=v[3]-9.81*dt
            z=z+v[3]*dt
            lowest=math.min(lowest,z)
        end
        assert(math.abs(z+.00141)<.005 and math.abs(v[3])<.002 and math.abs(v[1])<.01)
        print(string.format("PASS torso proxy %d Hz, lowest %.3f m, settled %.3f m",rate,lowest,z))
    end
end

do
    local dims=source:match("(local dims17=.-)local function extend17")
    local body=source:match("(function water27.force.-)function water27.step")
    local force=assert(load("local water27={} local core={[0]=true,[7]=true,[8]=true} local function clamp19(x) return math.max(0,math.min(1,x)) end "..dims..body.." return water27.force"))()
    for _,rate in ipairs({30,60,120}) do
        local dt=1/rate
        local function impulse(i,z)
            local v,w=force(i,z,0,{1,0,0},{0,1,0},dt,9.81)
            return v[3]/(dt*9.81),w[2]
        end
        local torso,spin=impulse(8,-.17)
        local upper,armspin=impulse(10,-.17)
        local fore=impulse(11,-.17)
        local hand=impulse(12,-.17)
        assert(torso>upper and upper>fore and fore>1 and hand<1 and armspin>spin)
        for i=0,15 do assert(impulse(i,-1)>1) end
    end
    print("PASS reduced limb damping, graded lift, hand immersion and deep recovery")
end
