// Uses an existing Playwright installation; no app dependency is added.
import assert from 'node:assert/strict';
import http from 'node:http';
import {readFile, mkdir, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url));
assert.ok(process.env.NULL_PLAYWRIGHT_MODULE, 'Point NULL_PLAYWRIGHT_MODULE at an existing playwright-core/index.mjs');
const {chromium} = await import(pathToFileURL(process.env.NULL_PLAYWRIGHT_MODULE).href);
const types = {'.html':'text/html', '.css':'text/css', '.js':'text/javascript', '.ttf':'font/ttf'};
const server = http.createServer(async (request,response) => {
  try {
    const pathname = decodeURIComponent(new URL(request.url, 'http://127.0.0.1').pathname);
    const target = path.resolve(root, `.${pathname==='/'?'/index.html':pathname}`);
    assert.ok(target.startsWith(root + path.sep));
    const data = await readFile(target);
    response.writeHead(200, {'Content-Type':types[path.extname(target)]||'application/octet-stream'});
    response.end(data);
  } catch { response.writeHead(404); response.end('Not found'); }
});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
const origin=`http://127.0.0.1:${server.address().port}`;
const output=path.join(root,'previews');
await mkdir(output,{recursive:true});
let browser;
const errors=[];
const results=[];
try {
  browser=await chromium.launch({channel:'chrome',headless:true});
  const page=await browser.newPage({viewport:{width:1440,height:900},deviceScaleFactor:1});
  page.on('pageerror',error=>errors.push(error.message));
  async function open(mode,width,height,state='full',view=width<801&&state==='full'?'home':'list') {
    await page.setViewportSize({width,height});
    await page.goto(`${origin}/?mode=${mode}&state=${state}&view=${view}`);
    await page.evaluate(async()=>{await document.fonts.load('16px "Host Grotesk"');await document.fonts.load('16px "Atkinson Hyperlegible Mono"');});
    await page.evaluate(()=>document.fonts.ready);
    assert.equal(await page.evaluate(()=>document.fonts.check('16px "Host Grotesk"')),true);
    assert.equal(await page.evaluate(()=>document.fonts.check('16px "Atkinson Hyperlegible Mono"')),true);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),`Horizontal overflow: ${mode}/${width}`);
    return page;
  }
  for (const mode of ['dark','light']) {
    for (const width of [320,390,800,1440,1920]) {
      await open(mode,width,width<801?844:900);
      const checks=await page.evaluate(()=>{
        const parse=colour=>{const canvas=document.createElement('canvas');canvas.width=canvas.height=1;const ctx=canvas.getContext('2d');ctx.fillStyle=colour;ctx.fillRect(0,0,1,1);return [...ctx.getImageData(0,0,1,1).data].slice(0,3).map(v=>v/255);};
        const luminance=colour=>parse(colour).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4).reduce((sum,v,i)=>sum+v*[.2126,.7152,.0722][i],0);
        const contrast=(a,b)=>{const x=luminance(a),y=luminance(b);return(Math.max(x,y)+.05)/(Math.min(x,y)+.05);};
        const css=getComputedStyle(document.documentElement);
        return {
          ink:contrast(css.getPropertyValue('--color-ink'),css.getPropertyValue('--color-paper')),
          muted:contrast(css.getPropertyValue('--color-muted'),css.getPropertyValue('--color-paper-2')),
          primary:contrast(css.getPropertyValue('--color-accent-ink'),css.getPropertyValue('--color-accent')),
        };
      });
      for(const [role,value]of Object.entries(checks))assert.ok(value>=4.5,`${mode}/${role} contrast ${value}`);
      results.push({mode,width,contrast:checks});
      if(width===390||width===1440) await page.screenshot({path:path.join(output,`${width===390?'phone':'desktop'}-${mode}.png`)});
    }
    await open(mode,390,844,'full','detail');
    await page.screenshot({path:path.join(output,`phone-detail-${mode}.png`)});
    await open(mode,390,844,'locked');
    assert.equal(await page.locator('.locked-pane').isVisible(),true);
    assert.equal(await page.locator('.content').isVisible(),false);
    await page.screenshot({path:path.join(output,`phone-locked-${mode}.png`)});
    await page.getByRole('button',{name:'Open demo'}).click();
    assert.equal(await page.locator('.content').isVisible(),true);
    for(const state of ['empty','error','loading']) {
      await open(mode,390,844,state);
      await page.screenshot({path:path.join(output,`phone-${state}-${mode}.png`)});
    }
  }
  await open('dark',1440,900);
  await page.keyboard.press('Control+k');
  assert.equal(await page.locator('#desktop-search').evaluate(node=>node===document.activeElement),true);
  await page.locator('#desktop-search').fill('Cloud');
  assert.equal(await page.getByRole('option',{name:/Cloud desk/}).count(),1);
  await page.keyboard.press('Control+l');
  assert.equal(await page.locator('.locked-pane').isVisible(),true);
  await open('dark',390,844);
  await page.getByRole('button',{name:'Open all vault items'}).click();
  await page.getByRole('option',{name:/Cloud desk/}).click();
  assert.equal(await page.locator('.detail-pane').isVisible(),true);
  await page.getByRole('button',{name:'Reveal demo value'}).click();
  assert.equal(await page.locator('#secret').textContent(),'synthetic-demo-value');
  await page.emulateMedia({reducedMotion:'reduce'});
  assert.equal(await page.locator('#lock').evaluate(node=>getComputedStyle(node).transitionDuration),'0s');
  assert.deepEqual(errors,[]);
  await writeFile(path.join(output,'browser-checks.json'),JSON.stringify({viewports:results,errors,interactions:'passed',renderer:'Existing Playwright with installed Chrome'},null,2));
  console.log(`Browser checks passed: ${results.length} theme/viewports, keyboard, search, selection, reveal, lock, reduced motion.`);
} finally {
  await browser?.close();
  await new Promise(resolve=>server.close(resolve));
}
