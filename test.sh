#!/usr/bin/env bash
echo "test"
nvim --headless \
 --cmd "lua vim.opt.runtimepath:prepend(vim.fn.getcwd())"\
 --cmd "lua package.cpath = vim.fn.getcwd()..'/target/debug/?.so;'..package.cpath" \
 -c "lua require('reviewer-nvim').list_reviews()" \
 -c "q"
