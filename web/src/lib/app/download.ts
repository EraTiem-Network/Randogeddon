// A download as the old app starts one (app/Platform.kt's download, Platform.wasmJs.kt's jsDownload): a link to the
// origin's [path] with `download`, clicked and gone again; the server's answer names the file.

export function download(path: string) {
  const link = document.createElement('a');
  link.href = path;
  link.download = '';
  document.body.appendChild(link);
  link.click();
  link.remove();
}
