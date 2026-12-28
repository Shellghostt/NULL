import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFile, writeFile, readdir, lstat, realpath, mkdir, mkdtemp, copyFile, rm } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

// A local/CI packaging rehearsal. It does not sign, install or publish releases.
const [platform, input, destination] = process.argv.slice(2);
if (!['windows', 'linux', 'android'].includes(platform) || !input || !destination) {
  throw new Error('Usage: node scripts/package-preview.mjs windows|linux|android <bundle-or-apk> <output-directory>');
}
const root = fileURLToPath(new URL('../', import.meta.url));
const version = /^version:\s*(\d+\.\d+\.\d+)\+\d+\s*$/m.exec(await readFile(path.join(root,'app/pubspec.yaml'),'utf8'))?.[1];
if (!version) throw new Error('Expected a versioned app.');
const source = await realpath(input), output = path.resolve(destination);
const within = (parent, child) => { const relative = path.relative(parent,child); return relative === '' || (!relative.startsWith('..'+path.sep) && relative !== '..' && !path.isAbsolute(relative)); };
if (within(source, output) || within(output, source)) throw new Error('Bundle and output must be separate.');
await mkdir(output,{recursive:true});
const staging = await mkdtemp(path.join(output,'.package-'));
const unpacked = await mkdtemp(path.join(output,'.verify-'));
const sha = async filename => createHash('sha256').update(await readFile(filename)).digest('hex');
// Git Bash prepends GNU tar on hosted Windows runners; it cannot create ZIPs.
// Select Windows' ZIP-capable bsdtar explicitly instead of depending on PATH.
const archiveTool = process.platform === 'win32'
  ? path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'tar.exe')
  : 'tar';
const run = args => {
  const result = spawnSync(archiveTool,args,{encoding:'utf8',windowsHide:true});
  if(result.error || result.status!==0) throw new Error('Archive creation or verification failed.');
  return result.stdout;
};
try {
  const files = [];
  async function copy(relative) {
    const original = path.join(source,relative), info = await lstat(original);
    if (info.isSymbolicLink()) {
      const target = await realpath(original);
      if (!within(source,target) || !(await lstat(target)).isFile()) throw new Error('Bundle contains an unsafe link.');
    } else if (info.isDirectory()) {
      await mkdir(path.join(staging,relative),{recursive:true});
      for (const name of (await readdir(original)).sort()) await copy(path.join(relative,name));
      return;
    } else if (!info.isFile()) throw new Error('Unsupported bundle entry.');
    if (/(?:\.sqlite(?:-[a-z]+)?|\.db|\.jks|\.keystore|\.pem|\.nullbackup)$/i.test(relative) || /(^|[/\\])(?:\.env(?:\..*)?|\.dev\.vars(?:\..*)?|key\.properties)$/.test(relative)) {
      throw new Error('Bundle contains a forbidden data or credential file.');
    }
    const target = path.join(staging,relative);
    await mkdir(path.dirname(target),{recursive:true});
    await copyFile(original,target);
    files.push({path:relative.split(path.sep).join('/'),bytes:(await lstat(target)).size,sha256:await sha(target)});
  }
  let artifact;
  if (platform === 'android') {
    if (!(await lstat(source)).isFile() || !source.endsWith('.apk')) throw new Error('Expected an APK.');
    artifact=`null-${version}-android-arm64-preview.apk`;
    await copyFile(source,path.join(output,artifact));
    if(await sha(source)!==await sha(path.join(output,artifact))) throw new Error('APK copy mismatch.');
    files.push({path:artifact,bytes:(await lstat(source)).size,sha256:await sha(source)});
  } else {
    const required = platform === 'windows'
      ? ['null_vault.exe','flutter_windows.dll','libsodium.dll','sqlite3.dll','data/icudtl.dat','data/flutter_assets/AssetManifest.bin']
      : ['null_vault','lib/libflutter_linux_gtk.so','data/icudtl.dat','data/flutter_assets/AssetManifest.bin'];
    for (const name of required) {
      if(!(await lstat(path.join(source,name))).isFile()) throw new Error('Required runtime file missing.');
    }
    await copy('');
    const notice='NULL development preview. Synthetic data only. This portable archive is a packaging rehearsal, not a signed production installer.\n';
    await writeFile(path.join(staging,'PREVIEW.txt'),notice);
    files.push({path:'PREVIEW.txt',bytes:Buffer.byteLength(notice),sha256:await sha(path.join(staging,'PREVIEW.txt'))});
    artifact=`null-${version}-${platform}-x64-preview.${platform==='windows'?'zip':'tar.gz'}`;
    run(platform==='windows'?['-a','-cf',path.join(output,artifact),'-C',staging,'.']:['-czf',path.join(output,artifact),'-C',staging,'.']);
    const entries=run(['-tf',path.join(output,artifact)]).split(/\r?\n/).filter(Boolean);
    if(entries.some(entry=>entry.startsWith('/')||entry.split('/').includes('..'))) throw new Error('Unsafe archive entry.');
    run(['-xf',path.join(output,artifact),'-C',unpacked]);
    for(const file of files) {
      if(await sha(path.join(unpacked,file.path))!==file.sha256) throw new Error('Extracted runtime checksum mismatch.');
    }
  }
  const manifest=`null-${version}-${platform}-preview.manifest.json`;
  await writeFile(path.join(output,manifest),JSON.stringify({version,platform,preview:true,artifact,files},null,2)+'\n');
  await writeFile(path.join(output,'SHA256SUMS'),`${await sha(path.join(output,artifact))}  ${artifact}\n${await sha(path.join(output,manifest))}  ${manifest}\n`);
  console.log(`${platform} preview packaged and verified (${files.length} files).`);
} finally {
  // Both directories were created by mkdtemp inside the explicit output folder.
  for(const owned of [staging,unpacked]) {
    if(!within(output,owned)||owned===output) throw new Error('Unsafe temporary directory.');
    await rm(owned,{recursive:true,force:true});
  }
}
