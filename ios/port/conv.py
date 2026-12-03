# Web shader (GLSL ES 1.0, as the page compiles it) -> GLSL 4.50 with the same code -> SPIR-V -> Metal.
# Only the wrapping changes: uniforms go in one block, samplers get numbered bindings, texture2D -> texture, gl_FragColor -> an output.
import re,json,subprocess,sys,os
names=['prep','mix','blur','hsrc','mix2','hotw','hmix','lerp','film','hot','flare','lum','fx']
layout={}
decl=re.compile(r'\buniform\s+(\w+)\s+([^;]+);')
for n in names:
    s=open(f'glsl/{n}.frag').read()
    s=re.sub(r'precision\s+\w+\s+float\s*;','',s)
    unis=[];samps=[]
    def take(m):
        ty=m.group(1)
        for part in m.group(2).split(','):
            part=part.strip()
            if ty=='sampler2D': samps.append(part)
            else: unis.append((ty,part))
        return ''
    s=decl.sub(take,s)
    assert 'uniform' not in s, (n,'uniform left')
    s=s.replace('varying vec2 vUv;','layout(location=0) in vec2 vUv;\nlayout(location=0) out vec4 oColor;')
    s=re.sub(r'\btexture2D\b','texture',s); s=re.sub(r'\bgl_FragColor\b','oColor',s)
    head='#version 450\n'
    if unis: head+='layout(std140,set=0,binding=0) uniform UB {\n'+''.join(f'  {t} {p};\n' for t,p in unis)+'};\n'
    for i,sm in enumerate(samps): head+=f'layout(set=0,binding={i+1}) uniform sampler2D {sm};\n'
    open(f'spv/{n}.frag','w').write(head+s)
    r=subprocess.run(['glslangValidator','-V','--target-env','vulkan1.0','-S','frag','-o',f'spv/{n}.spv',f'spv/{n}.frag'],capture_output=True,text=True)
    if r.returncode: print(n,'COMPILE FAIL\n',r.stdout[-2500:]);sys.exit(1)
    fn='fs_'+n
    r=subprocess.run(['spirv-cross',f'spv/{n}.spv','--msl','--msl-version','20100','--msl-ios','--msl-decoration-binding','--rename-entry-point','main',fn,'frag','--output',f'msl/{n}.metal'],capture_output=True,text=True)
    if r.returncode: print(n,'MSL FAIL',r.stderr);sys.exit(1)
    r=subprocess.run(['spirv-cross',f'spv/{n}.spv','--reflect'],capture_output=True,text=True);ref=json.loads(r.stdout)
    mem=[]
    if unis:
        ty=ref['ubos'][0]['type']; T=ref['types'][ty]
        for m in T['members']:
            mem.append({'name':m['name'],'type':m['type'],'offset':m['offset'],'array':m.get('array',[0])[0] if m.get('array') else 0,'stride':m.get('array_stride',0)})
        size=ref['ubos'][0]['block_size']
    else: size=0
    layout[n]={'fn':fn,'size':size,'uniforms':mem,'samplers':samps}
    print(f'{n:6s} ok  uniforms={len(mem):3d} bytes={size:5d} samplers={samps}')
json.dump(layout,open('layout.json','w'),indent=1)
