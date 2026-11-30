#!/usr/bin/env bash
# M1-08: new login shells create files without permissions for other users.
# Services and shared deployments must set their required modes explicitly.
umask 027
