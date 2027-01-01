// Downloads by a link made for them, clicked and gone again: a file of the server's, which its answer names, or a text
// the page has.

export function download(path: string) {
  follow(path, '');
}

/** Saves [text] as the file [name]. */
export function saveText(name: string, text: string) {
  const url = URL.createObjectURL(new Blob([text], { type: 'text/plain' }));
  follow(url, name);
  // Once the browser has taken it
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

function follow(path: string, name: string) {
  const link = document.createElement('a');
  link.href = path;
  link.download = name;
  document.body.appendChild(link);
  link.click();
  link.remove();
}
