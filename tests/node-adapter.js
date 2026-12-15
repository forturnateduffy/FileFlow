'use strict';

const fs = require('fs');
const path = require('path');

/**
 * Node.js implementation of the FileSystemAdapter used by FileFlowEngine.
 * This is the same contract as the OpenHarmony adapter in the application.
 */
class NodeFsAdapter {
  exists(target) {
    return fs.existsSync(target);
  }

  stat(target) {
    const info = fs.statSync(target);
    return {
      isDirectory: info.isDirectory(),
      size: info.size,
      mtime: info.mtimeMs
    };
  }

  list(target) {
    return fs.readdirSync(target);
  }

  readText(target) {
    return fs.readFileSync(target, 'utf8');
  }

  writeText(target, content) {
    fs.writeFileSync(target, content, 'utf8');
  }

  makeDirectory(target) {
    fs.mkdirSync(target);
  }

  removeFile(target) {
    fs.unlinkSync(target);
  }

  removeDirectory(target) {
    fs.rmdirSync(target);
  }

  rename(oldPath, newPath) {
    fs.renameSync(oldPath, newPath);
  }

  copyFile(source, destination) {
    fs.copyFileSync(source, destination);
  }
}

function toForwardSlashes(target) {
  return target.replace(/\\/g, '/');
}

module.exports = {
  NodeFsAdapter,
  toForwardSlashes
};
