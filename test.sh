#!/usr/bin/env bash
# nvim --headless \
#   --cmd "lua package.cpath = vim.fn.getcwd()..'/target/debug/?.so;'..package.cpath" \
#   --cmd "lua package.path = vim.fn.getcwd()..'/lua/?.lua;'..vim.fn.getcwd()..'/lua/?/init.lua;'..vim.fn.getcwd()..'/lua/reviewer-nvim/?.lua;'..package.path" \
#   -c "lua require('reviewer-nvim').list_reviews()" \
#   -c "q"
nvim --headless \
 --cmd "lua vim.opt.runtimepath:prepend(vim.fn.getcwd())" \
 --cmd "lua package.cpath = vim.fn.getcwd()..'/target/debug/?.so;'..package.cpath" \
 -c "lua require('reviewer-nvim').list_reviews()" \
 -c "q"

