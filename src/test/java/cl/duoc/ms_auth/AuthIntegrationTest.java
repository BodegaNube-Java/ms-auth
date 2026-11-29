package cl.duoc.ms_auth;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Pruebas de integracion: levantan la app completa con H2 y prueban
 * los endpoints por HTTP (controller -> service -> BD).
 * Cada test hace rollback al terminar, gracias a @Transactional.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class AuthIntegrationTest {

    private static final String JSON_USUARIO =
            "{\"email\":\"tienda@test.cl\",\"password\":\"claveSegura123\"}";

    @Autowired
    private MockMvc mockMvc;

    private void registrarUsuario() throws Exception {
        mockMvc.perform(post("/api/v1/auth/registro")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(JSON_USUARIO))
                .andExpect(status().isCreated());
    }

    @Test
    void registroCreaUsuarioConRolComercio() throws Exception {
        mockMvc.perform(post("/api/v1/auth/registro")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(JSON_USUARIO))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.email").value("tienda@test.cl"))
                .andExpect(jsonPath("$.rol").value("COMERCIO"))
                .andExpect(jsonPath("$.id").exists());
    }

    @Test
    void registroConEmailRepetidoDevuelve409() throws Exception {
        registrarUsuario();

        mockMvc.perform(post("/api/v1/auth/registro")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(JSON_USUARIO))
                .andExpect(status().isConflict());
    }

    @Test
    void registroConDatosInvalidosDevuelve400() throws Exception {
        mockMvc.perform(post("/api/v1/auth/registro")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"no-es-email\",\"password\":\"123\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void loginDevuelveTokenYMeRetornaElUsuario() throws Exception {
        registrarUsuario();

        // El login normaliza el email, por eso se prueba con mayusculas
        String respuesta = mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"TIENDA@test.cl\",\"password\":\"claveSegura123\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.tipo").value("Bearer"))
                .andReturn().getResponse().getContentAsString();

        String token = JsonPath.read(respuesta, "$.token");

        mockMvc.perform(get("/api/v1/auth/me")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.email").value("tienda@test.cl"))
                .andExpect(jsonPath("$.rol").value("COMERCIO"));
    }

    @Test
    void loginConPasswordIncorrectaDevuelve401() throws Exception {
        registrarUsuario();

        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"tienda@test.cl\",\"password\":\"otraClave999\"}"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void meConTokenInvalidoDevuelve401() throws Exception {
        mockMvc.perform(get("/api/v1/auth/me")
                        .header("Authorization", "Bearer token-falso"))
                .andExpect(status().isUnauthorized());
    }
}
