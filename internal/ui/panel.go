package ui

import (
	"fmt"
	"strings"

	"github.com/hajimehoshi/ebiten/v2/text/v2"

	"aftermath/internal/render"
	"aftermath/internal/sim"
)

// districtBody mostra as informações do bairro selecionado.
func (u *UI) districtBody(c *column, v View) panelLayout {
	id := v.Sel.District
	d := v.City.District(id)
	st := v.State.District(id)
	own := st.Controller == v.State.Player
	c.header(d.Name, "Bairro "+d.Kind.String(), colText)

	c.section("CONTROLE")
	present := false
	for _, f := range []sim.Faction{sim.Government, sim.Rebels} {
		if sh := v.State.Share(f, id); sh > 0 {
			present = true
			c.chip(render.FactionColor(f), fmt.Sprintf("%s · %.0f%% do bairro", f, sh*100))
		}
	}
	if !present {
		c.note("Sem controle · território infestado", colMuted)
	}
	var tags []string
	if own {
		tags = append(tags, "Seu território")
	}
	if v.State.IsFrontier(id) {
		tags = append(tags, "Fronteira")
	}
	if len(tags) > 0 {
		c.note(strings.Join(tags, " · "), colAccent)
	}
	c.y += 2

	c.section("INFECÇÃO")
	bar(c.dst, c.x0, c.y+4, c.x1-c.x0-110, 10, st.Infection, render.InfectionColor(st.Infection))
	drawText(c.dst, fmt.Sprintf("%.0f%% · %s", st.Infection*100, st.InfectionLevel()), u.theme.Face(14, false), c.x1, c.y, colText, text.AlignEnd)
	c.y += 22
	c.row("Infectados estimados", fmt.Sprintf("~%d", roundTo(v.State.InfectedIn(id), 50)), colText)
	c.y += 2

	c.section("POPULAÇÃO E PRESENÇA MILITAR")
	if own && st.HousingCapacity() > 0 {
		c.row("Sobreviventes", fmt.Sprintf("%d / %d", st.Population, st.HousingCapacity()), colText)
	} else {
		c.row("Sobreviventes", fmt.Sprint(st.Population), colText)
	}
	soldiers := v.State.Soldiers(st.Controller, id)
	switch {
	case own && st.SoldierCapacity() > 0:
		c.row("Soldados", fmt.Sprintf("%d / %d", soldiers, st.SoldierCapacity()), colText)
	case soldiers > 0:
		c.row("Soldados", fmt.Sprint(soldiers), colText)
	default:
		c.row("Soldados", "Nenhum", colText)
	}
	c.y += 2

	// Produção: sua parte (proporcional aos tiles que você controla) e o potencial do bairro.
	share := v.State.Share(v.State.Player, id)
	if share > 0 {
		c.section(fmt.Sprintf("PRODUÇÃO DIÁRIA · SUA PARTE (%.0f%%)", share*100))
	} else {
		c.section("PRODUÇÃO DIÁRIA · POTENCIAL DO BAIRRO")
	}
	body := u.theme.Face(14, false)
	for r := sim.Resource(0); r < sim.NumResources; r++ {
		resourceIcon(c.dst, r, float32(c.x0), float32(c.y+2), 13)
		drawText(c.dst, r.String(), body, c.x0+20, c.y, colText, text.AlignStart)
		if share > 0 {
			drawText(c.dst, "+"+strings.Replace(fmt.Sprintf("%.1f", st.Yield[r]*share), ".", ",", 1), body, c.x1, c.y, colText, text.AlignEnd)
			drawText(c.dst, fmt.Sprintf("de %.0f", st.Yield[r]), u.theme.Face(12, false), c.x1-60, c.y+2, colMuted, text.AlignEnd)
		} else {
			drawText(c.dst, fmt.Sprintf("+%.0f", st.Yield[r]), body, c.x1, c.y, colText, text.AlignEnd)
		}
		c.y += 20
	}
	c.y += 2

	var l panelLayout
	l.manage, l.build = u.facilityList(c, v, id, own)
	return l
}
