--!strict

-- The Gumdrop UI kit facade (docs/design-system.md). Screens require only this module (and UI.Types for
-- types); every colour, font and size comes from UI.Theme through the components below.
local Button = require(script.Components.Button)
local Display = require(script.Components.Display)
local Dock = require(script.Components.Dock)
local Guide = require(script.Components.Guide)
local Layout = require(script.Layout)
local Motion = require(script.Motion)
local Row = require(script.Components.Row)
local Scale = require(script.Scale)
local Shell = require(script.Shell)
local Theme = require(script.Theme)
local Toasts = require(script.Components.Toasts)
local Types = require(script.Types)

export type Button = Types.Button
export type ButtonProps = Types.ButtonProps
export type Display = Types.Display
export type Dock = Types.Dock
export type Fit = Types.Fit
export type Guide = Types.Guide
export type GuideCard = Types.GuideCard
export type Root = Types.Root
export type Row = Types.Row
export type RowProps = Types.RowProps
export type Shell = Types.Shell
export type Tab = Types.Tab
export type Toasts = Types.Toasts
export type Variant = Types.Variant

return table.freeze({
	Theme = Theme,
	Layout = Layout,
	Motion = Motion,
	-- Creates a kit screen (a ScreenGui) on a Theme.Layer; components go in its Frame.
	Mount = Scale.Mount,
	Button = Button,
	Display = Display,
	Dock = Dock,
	Guide = Guide,
	Row = Row,
	Shell = Shell,
	Toasts = Toasts,
})
